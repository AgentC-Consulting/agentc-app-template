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

  # Reachable session roles in the application.
  enum Role
    # Visitor with no active session.
    Anonymous

    # Signed-in regular user (`Users::Regular`).
    Regular

    # Signed-in administrator (`Users::Admin`).
    Admin
  end

  # Action categories accepted by `McpTools::UserProfileTool`.
  enum ToolAction
    # Read the signed-in user's profile.
    Get

    # Profile edit placeholder (not yet implemented).
    Update

    # Any unrecognized or missing action.
    Unknown
  end

  # Moves exercised from every reachable session state during the proof walk.
  enum Move
    # Visit public pages.
    OpenPublicPage

    # Visit private pages.
    OpenPrivatePage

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

  # Returns `true` when *role* has permission to list or invoke *tool_name*.
  def self.tool_allowed?(tool_name : String, role : Role) : Bool
    return false if role.anonymous?
    role.admin? || !tool_name.includes?("admin")
  end

  # Classifies an incoming profile tool *action* string.
  def self.classify_tool_action(action : String) : ToolAction
    case action
    when "get"    then ToolAction::Get
    when "update" then ToolAction::Update
    else               ToolAction::Unknown
    end
  end

  # Returns the expected `Role` after applying *move* from *current*.
  def self.next_role(current : Role, move : Move) : Role
    case move
    when Move::RightRegularPassword then Role::Regular
    when Move::RightAdminPassword   then Role::Admin
    when Move::SignOut              then Role::Anonymous
    else                                 current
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
