# Shared declaration of sign-in, session, and MCP tool permission rules.
#
# The running controllers, pipes, components, seeds, and the state-machine
# proof walk all read from this single declaration so the rules cannot drift.
module AccessRules
  # Minimum accepted password length for sign-in, form validation, and seeds.
  MIN_PASSWORD_LENGTH = 6_u8

  # Public pages accessible regardless of session state.
  PUBLIC_PAGES = {"/", "/login"}

  # Private routes that require an authenticated session.
  PRIVATE_PAGES = {"/dashboard", "/profile", "/settings", "/mcp/tools"}

  # Plain-word rule: only matching credentials sign a visitor in.
  RULE_RIGHT_PASSWORD = "only a right password signs a person in"

  # Plain-word rule: signing out blocks every private page until sign-in.
  RULE_SIGN_OUT_PRIVATE_PAGES = "after signing out every private page asks for sign-in"

  # Plain-word rule: unauthorized tool calls are refused with 403 or sign-in redirect.
  RULE_PERMISSION_REFUSED = "a person without the permission is refused"

  # Plain-word rule: anonymous visitors are redirected to sign-in on private pages.
  RULE_ANONYMOUS_PRIVATE_PAGES = "every private page asks an anonymous visitor to sign in"

  # Plain-word rule: signed-in responses expose only the signed-in account.
  RULE_OWN_ACCOUNT_ONLY = "a signed-in person sees only their own account"

  # Plain-word rule: the login form accepts only a valid email and 6+ character password.
  RULE_FORM_VALIDATION = "the login form is valid only when email is valid and password has at least six characters"

  # Carries the sign-in verdict and the exact feedback for both fields.
  record LoginVerdict, email_error : String?, password_error : String? do
    # Reports whether both fields can be submitted.
    def valid? : Bool
      email_error.nil? && password_error.nil?
    end
  end

  # Checks the typed fields together, before any account lookup.
  def self.validate_login(email : String, password : String) : LoginVerdict
    email_error = if email.empty?
                    "Email is required"
                  elsif !email.matches?(/\A[\w+\-.]+@[a-z\d\-]+(\.[a-z\d\-]+)*\.[a-z]+\z/i)
                    "Invalid email format"
                  end
    password_error = if password.empty?
                       "Password is required"
                     elsif !password_long_enough?(password)
                       "Password must be at least #{MIN_PASSWORD_LENGTH} characters"
                     end
    LoginVerdict.new(email_error, password_error)
  end

  # Reachable session roles in the application.
  enum Role : UInt8
    # Visitor with no active session.
    Anonymous

    # Signed-in regular user (`Users::Regular`).
    Regular

    # Signed-in administrator (`Users::Admin`).
    Admin
  end

  # Names the minimum permission declared by a registered tool.
  enum Permission : UInt8
    SignedIn
    Admin
  end

  # Describes the result of a tool decision before response formatting.
  enum ToolOutcome : UInt8
    SignedOut
    NotFound
    Refused
    BadRequest
    NotBuiltYet
    Done
  end

  RULE_MISSING_TOOL = "a missing tool returns 404 Tool not found"
  RULE_BAD_ACTION   = "a missing or unknown action asks for action get"
  RULE_UPDATE       = "profile updates explain that editable fields are not built yet"
  RULE_BLANK_EMAIL  = "a blank email returns to sign-in and preserves the current role"
  RULE_ROTATION     = "sign-in gives a new session id and the previous id stops working"
  RULE_JSON         = "malformed JSON reaching the tool returns 422 Invalid tool request"
  RULE_SIGN_OUT     = "sign-out leaves the visitor anonymous"

  # Moves exercised from every reachable session state during the proof walk.
  enum Move : UInt8
    # Visit public pages.
    OpenPublicPage

    # Visit private pages.
    OpenPrivatePage

    # Submit a whitespace-only email.
    BlankEmail

    # Sign in through the regular JSON flow with an existing session.
    RotateSession

    # Submit a wrong password.
    WrongPassword

    # Submit a password shorter than `MIN_PASSWORD_LENGTH`.
    ShortPassword

    # Submit the right password for a regular account.
    RightRegularPassword

    # Submit the right password for an admin account.
    RightAdminPassword

    # Sign out via `/logout`.
    SignOut

    # Call the shared `user_profile` MCP tool.
    CallSharedTool

    # Call an admin-only MCP tool.
    CallAdminTool

    # Call an unregistered MCP tool.
    CallMissingTool

    # Request an unimplemented profile edit.
    UpdateProfile

    # Send an unsupported action.
    UnknownAction

    # Send a request without an action.
    MissingAction

    # Pass malformed text to the typed request parser.
    MalformedJson
  end

  # Returns `true` when *password* meets the minimum length requirement.
  def self.password_long_enough?(password : String) : Bool
    password.size >= MIN_PASSWORD_LENGTH
  end

  # Returns `true` when *email* and *password* meet pre-lookup credential requirements.
  def self.credentials_acceptable?(email : String, password : String) : Bool
    !email.blank? && password_long_enough?(password)
  end

  # Maps a stored session `user_type` string to its `Role`.
  def self.role_from_session(user_type : String?) : Role
    case user_type
    when "regular" then Role::Regular
    when "admin"   then Role::Admin
    else                Role::Anonymous
    end
  end

  # Maps an authenticated `Role` to its session `user_type` value.
  def self.session_user_type(role : Role) : String
    case role
    when Role::Admin   then "admin"
    when Role::Regular then "regular"
    else                    ""
    end
  end

  # Returns `true` when *role* may access private routes.
  def self.private_page_allowed?(role : Role) : Bool
    !role.anonymous?
  end

  # Decides access before action dispatch. A missing tool has no permission
  # declaration. Only a registered tool can produce a successful result.
  def self.decide_tool(role : Role, permission : Permission?, action : String) : ToolOutcome
    return ToolOutcome::SignedOut if role.anonymous?
    return ToolOutcome::NotFound unless permission
    return ToolOutcome::Refused if permission.admin? && !role.admin?

    case action
    when "get"    then ToolOutcome::Done
    when "update" then ToolOutcome::NotBuiltYet
    else               ToolOutcome::BadRequest
    end
  end

  # Returns the expected `Role` after applying *move* from *current*.
  def self.next_role(current : Role, move : Move) : Role
    case move
    when Move::RightRegularPassword, Move::RotateSession then Role::Regular
    when Move::RightAdminPassword                        then Role::Admin
    when Move::SignOut                                   then Role::Anonymous
    else                                                      current
    end
  end

  # Computes all session roles reachable from `Role::Anonymous` via `Move`.
  def self.reachable_roles : Array(Role)
    visited = [Role::Anonymous]
    queue = [Role::Anonymous]
    while current = queue.shift?
      Move.each do |move|
        target = next_role(current, move)
        unless visited.includes?(target)
          visited << target
          queue << target
        end
      end
    end
    visited
  end
end
