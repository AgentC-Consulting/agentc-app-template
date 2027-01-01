require "./spec_helper"
require "../support/walk_work"

private REGULAR_EMAIL = "walk-user@example.com"
private ADMIN_EMAIL   = "walk-admin@example.com"
private SHORT_EMAIL   = "walk-short@example.com"
private RIGHT_PASS    = TestHelpers::SIX_CHARACTERS
private WRONG_PASS    = "abcdeg"
private SHORT_PASS    = "abcde"

private def assert_rule(condition : Bool, rule : String, detail : String) : Nil
  return if condition
  fail "Rule failed: \"#{rule}\" (#{detail})"
end

private def observed_role(visitor : SessionVisitor) : AccessRules::Role
  profile = visitor.visit("/profile")
  return AccessRules::Role::Anonymous if profile.status_code == 302 && profile.headers["Location"]? == "/login"
  return AccessRules::Role::Admin if profile.status_code == 200 && profile.body.includes?(ADMIN_EMAIL) && profile.body.includes?("Admin")
  return AccessRules::Role::Regular if profile.status_code == 200 && profile.body.includes?(REGULAR_EMAIL) && profile.body.includes?("Regular")
  fail "Unexpected profile response while observing role: HTTP #{profile.status_code} body=#{profile.body[0, 120].inspect}"
end

private alias Role = AccessRules::Role
private alias Move = AccessRules::Move
private alias Outcome = AccessRules::ToolOutcome
private alias Response = HTTP::Client::Response

# Each column starts in Anonymous, Regular or Admin, in that order.
private SAME_ROLES     = {Role::Anonymous, Role::Regular, Role::Admin}
private EXPECTED_ROLES = {
  Move::OpenPublicPage       => SAME_ROLES,
  Move::OpenPrivatePage      => SAME_ROLES,
  Move::WrongPassword        => SAME_ROLES,
  Move::ShortPassword        => SAME_ROLES,
  Move::BlankEmail           => SAME_ROLES,
  Move::RightRegularPassword => {Role::Regular, Role::Regular, Role::Regular},
  Move::RightAdminPassword   => {Role::Admin, Role::Admin, Role::Admin},
  Move::RotateSession        => {Role::Regular, Role::Regular, Role::Regular},
  Move::SignOut              => {Role::Anonymous, Role::Anonymous, Role::Anonymous},
  Move::CallSharedTool       => SAME_ROLES,
  Move::CallAdminTool        => SAME_ROLES,
  Move::CallMissingTool      => SAME_ROLES,
  Move::UpdateProfile        => SAME_ROLES,
  Move::UnknownAction        => SAME_ROLES,
  Move::MissingAction        => SAME_ROLES,
  Move::MalformedJson        => SAME_ROLES,
}

# The requests and sign-ins of each move, the same for every role.
private WORK_OF_MOVES = {
  Move::OpenPublicPage       => SentRequests.new(AccessRules::PUBLIC_PAGES.size.to_u32),
  Move::OpenPrivatePage      => SentRequests.new(AccessRules::PRIVATE_PAGES.size.to_u32),
  Move::WrongPassword        => SentRequests.new(5_u32, 2_u32),
  Move::ShortPassword        => SentRequests.new(2_u32, 1_u32),
  Move::BlankEmail           => SentRequests.new(3_u32, 1_u32),
  Move::RightRegularPassword => SentRequests.new(3_u32, 1_u32),
  Move::RightAdminPassword   => SentRequests.new(3_u32, 1_u32),
  Move::RotateSession        => SentRequests.new(3_u32, 1_u32),
  Move::SignOut              => SentRequests.new(2_u32 + AccessRules::PRIVATE_PAGES.size),
  Move::CallSharedTool       => SentRequests.new(2_u32),
  Move::CallAdminTool        => SentRequests.new(2_u32),
  Move::CallMissingTool      => SentRequests.new(2_u32),
  Move::UpdateProfile        => SentRequests.new(2_u32),
  Move::UnknownAction        => SentRequests.new(2_u32),
  Move::MissingAction        => SentRequests.new(2_u32),
  Move::MalformedJson        => SentRequests.new(2_u32),
}

# Looking at the role takes one request. A new visitor is looked at once, after
# signing in when the role needs it.
private WORK_OF_A_LOOK   = SentRequests.new(1_u32)
private WORK_OF_VISITORS = {
  Role::Anonymous => SentRequests.new(1_u32),
  Role::Regular   => SentRequests.new(4_u32, 1_u32),
  Role::Admin     => SentRequests.new(4_u32, 1_u32),
}

private TOOL_CASES = {
  Move::CallSharedTool  => {"user_profile", AccessRules::Permission::SignedIn, "get", {Outcome::SignedOut, Outcome::Done, Outcome::Done}},
  Move::CallAdminTool   => {"admin_example", AccessRules::Permission::Admin, "get", {Outcome::SignedOut, Outcome::Refused, Outcome::Done}},
  Move::CallMissingTool => {"missing", nil, "get", {Outcome::SignedOut, Outcome::NotFound, Outcome::NotFound}},
  Move::UpdateProfile   => {"user_profile", AccessRules::Permission::SignedIn, "update", {Outcome::SignedOut, Outcome::NotBuiltYet, Outcome::NotBuiltYet}},
  Move::UnknownAction   => {"user_profile", AccessRules::Permission::SignedIn, "other", {Outcome::SignedOut, Outcome::BadRequest, Outcome::BadRequest}},
  Move::MissingAction   => {"user_profile", AccessRules::Permission::SignedIn, "", {Outcome::SignedOut, Outcome::BadRequest, Outcome::BadRequest}},
}

private def redirect?(response : Response, path : String) : Bool
  response.status_code == 302 && response.headers["Location"]? == path
end

private def check_identity(response : Response, role : Role) : Nil
  email, other = role.admin? ? {ADMIN_EMAIL, REGULAR_EMAIL} : {REGULAR_EMAIL, ADMIN_EMAIL}
  assert_rule(response.status_code == 200 && response.body.includes?(email) && !response.body.includes?(other),
    AccessRules::RULE_OWN_ACCOUNT_ONLY, "#{role} HTTP #{response.status_code}")
end

private def check_pages(visitor : SessionVisitor, role : Role) : Nil
  allowed = {false, true, true}[role.value]
  assert_rule(AccessRules.private_page_allowed?(role) == allowed, AccessRules::RULE_ANONYMOUS_PRIVATE_PAGES, role.to_s)
  AccessRules::PRIVATE_PAGES.each do |path|
    response = visitor.visit(path, path == "/mcp/tools" ? "application/json" : "text/html")
    if allowed
      check_identity(response, role)
      if path == "/mcp/tools"
        visible = TOOL_CASES[Move::CallAdminTool][3][role.value].done?
        assert_rule(response.body.includes?("admin_example") == visible, AccessRules::RULE_PERMISSION_REFUSED, "#{role} catalog")
        response.body.should contain("user_profile")
      end
    else
      assert_rule(redirect?(response, "/login"), AccessRules::RULE_ANONYMOUS_PRIVATE_PAGES, path)
    end
  end
end

private def refusal?(response : Response, status : UInt16, message : String) : Bool
  response.status_code == status && response.body == %({"error":"#{message}","success":false})
end

private def check_tool(visitor : SessionVisitor, role : Role, move : Move) : Nil
  tool, permission, action, outcomes = TOOL_CASES[move]
  expected = outcomes[role.value]
  decision = AccessRules.decide_tool(role, permission, action)
  body = action.empty? ? "{}" : %({"action":"#{action}"})
  response = visitor.execute(tool, body)
  detail = "#{role} #{move} decision=#{decision} HTTP #{response.status_code}"
  rule = TOOL_RULES[expected]
  assert_rule(decision == expected, rule, detail)
  assert_rule(correct_tool_response?(response, expected), rule, detail)
  check_identity(response, role) if expected.done?
end

private TOOL_RULES = {
  Outcome::SignedOut   => AccessRules::RULE_ANONYMOUS_PRIVATE_PAGES,
  Outcome::NotFound    => AccessRules::RULE_MISSING_TOOL,
  Outcome::Refused     => AccessRules::RULE_PERMISSION_REFUSED,
  Outcome::BadRequest  => AccessRules::RULE_BAD_ACTION,
  Outcome::NotBuiltYet => AccessRules::RULE_UPDATE,
  Outcome::Done        => AccessRules::RULE_OWN_ACCOUNT_ONLY,
}

private def correct_tool_response?(response : Response, expected : Outcome) : Bool
  case expected
  when Outcome::SignedOut   then redirect?(response, "/login")
  when Outcome::NotFound    then refusal?(response, 404, "Tool not found")
  when Outcome::Refused     then refusal?(response, 403, "You don't have permission to execute this tool")
  when Outcome::BadRequest  then refusal?(response, 200, "Expected action get")
  when Outcome::NotBuiltYet then refusal?(response, 200, "Profile updates require editable profile fields")
  when Outcome::Done        then response.status_code == 200 && response.body.includes?(%("success":true))
  else                           false
  end
end

private def check_login(visitor : SessionVisitor, email : String, json : Bool) : Nil
  visitor.visit("/login")
  previous = visitor.session_store
  assert_rule(previous.id_from_request_live?, AccessRules::RULE_ROTATION, "expected a live initial session")
  response = visitor.sign_in("email=#{URI.encode_www_form(email)}&password=#{RIGHT_PASS}", json ? "application/json" : "text/html")
  accepted = json ? response.status_code == 200 && response.body == %({"redirect_url":"/dashboard"}) : redirect?(response, "/dashboard")
  assert_rule(accepted, AccessRules::RULE_RIGHT_PASSWORD, email)
  current = visitor.session_store
  rotated = current.id_from_request_live? && current.id_from_request != previous.id_from_request && !previous.id_from_request_live?
  assert_rule(rotated, AccessRules::RULE_ROTATION, email)
end

private def visitor_for(role : Role) : SessionVisitor
  visitor = SessionVisitor.new
  check_login(visitor, REGULAR_EMAIL, false) if role.regular?
  check_login(visitor, ADMIN_EMAIL, true) if role.admin?
  observed_role(visitor).should eq(role)
  visitor
end

private def check_refusal(visitor : SessionVisitor, role : Role, move : Move) : Nil
  case move
  when Move::BlankEmail
    response = visitor.sign_in("email=%20&password=#{RIGHT_PASS}")
    assert_rule(redirect?(response, "/login") && !AccessRules.credentials_acceptable?(" ", RIGHT_PASS), AccessRules::RULE_BLANK_EMAIL, move.to_s)
    visitor.visit("/login").body.should contain("There was a problem with the email or password. Please try again.")
  when Move::ShortPassword
    response = visitor.sign_in("email=#{URI.encode_www_form(SHORT_EMAIL)}&password=#{SHORT_PASS}")
    assert_rule(redirect?(response, "/login"), AccessRules::RULE_RIGHT_PASSWORD, move.to_s)
  when Move::WrongPassword
    response = visitor.sign_in("email=#{URI.encode_www_form(REGULAR_EMAIL)}&password=#{WRONG_PASS}")
    assert_rule(redirect?(response, "/login"), AccessRules::RULE_RIGHT_PASSWORD, move.to_s)
    assert_rule(observed_role(visitor) == role, AccessRules::RULE_RIGHT_PASSWORD, "wrong regular password")
    response = visitor.sign_in("email=#{URI.encode_www_form(ADMIN_EMAIL)}&password=#{WRONG_PASS}", "application/json")
    assert_rule(response.status_code == 200 && response.body == %({"redirect_url":"/login"}), AccessRules::RULE_RIGHT_PASSWORD, move.to_s)
  end
end

private def check_sign_out(visitor : SessionVisitor, role : Role) : Nil
  response = visitor.visit("/logout")
  assert_rule(redirect?(response, {"/login", "/", "/"}[role.value]), AccessRules::RULE_SIGN_OUT, role.to_s)
  assert_rule(observed_role(visitor).anonymous?, AccessRules::RULE_SIGN_OUT, role.to_s)
  AccessRules::PRIVATE_PAGES.each do |path|
    assert_rule(redirect?(visitor.visit(path), "/login"), AccessRules::RULE_SIGN_OUT_PRIVATE_PAGES, path)
  end
end

private def exercise(visitor : SessionVisitor, role : Role, move : Move) : Nil
  case move
  when Move::OpenPublicPage
    AccessRules::PUBLIC_PAGES.each { |path| assert_rule(visitor.visit(path).status_code == 200, "public pages stay open", path) }
  when Move::OpenPrivatePage
    check_pages(visitor, role)
  when Move::RightRegularPassword, Move::RotateSession
    check_login(visitor, REGULAR_EMAIL, move.rotate_session?)
  when Move::RightAdminPassword
    check_login(visitor, ADMIN_EMAIL, true)
  when Move::WrongPassword, Move::ShortPassword, Move::BlankEmail
    check_refusal(visitor, role, move)
  when Move::SignOut
    check_sign_out(visitor, role)
  when Move::MalformedJson
    response = visitor.execute("user_profile", "{", "text/plain")
    if role.anonymous?
      assert_rule(redirect?(response, "/login"), AccessRules::RULE_ANONYMOUS_PRIVATE_PAGES, move.to_s)
    else
      assert_rule(refusal?(response, 422, "Invalid tool request"), AccessRules::RULE_JSON, role.to_s)
    end
  else
    check_tool(visitor, role, move)
  end
end

describe "Sign-in and permission state-machine walk" do
  it "checks every move from every reachable role against the observed account" do
    regular = TestHelpers.create_regular_user(REGULAR_EMAIL, RIGHT_PASS)
    admin = TestHelpers.create_admin_user(ADMIN_EMAIL, RIGHT_PASS)
    short = TestHelpers.create_regular_user(SHORT_EMAIL, SHORT_PASS)
    admin.id.should eq(regular.id)

    reachable = AccessRules.reachable_roles
    reachable.should eq([Role::Anonymous, Role::Regular, Role::Admin])
    cases = 0_u8
    declared = SentRequests.new
    started_at = Time.instant
    work = WalkWork.measure(WalkWork.highest_password_cost([regular, admin, short].map(&.password_digest))) do
      reachable.each do |role|
        visitor = visitor_for(role)
        declared += WORK_OF_VISITORS[role]
        Move.each do |move|
          expected = EXPECTED_ROLES[move][role.value]
          already_sent = RequestHelper.sent
          exercise(visitor, role, move)
          sent = RequestHelper.sent - already_sent
          assert_rule(sent == WORK_OF_MOVES[move], "every move sends its declared requests and sign-ins", "#{role} #{move} #{sent}")
          actual = observed_role(visitor)
          assert_rule(actual == expected && AccessRules.next_role(role, move) == expected,
            "every move leaves the promised role", "#{role} #{move} expected #{expected} got #{actual}")
          declared += WORK_OF_MOVES[move] + WORK_OF_A_LOOK
          cases += 1_u8
          next if expected == role
          visitor = visitor_for(role)
          declared += WORK_OF_VISITORS[role]
        end
      end
    end
    elapsed = (Time.instant - started_at).total_seconds
    cases.should eq(48)
    SentRequests.new(work.requests, work.sign_ins).should eq(declared)
    work.over(WalkWork::LIMIT).should be_empty
    STDERR.puts "  [proof:SignInAndPermission] #{cases} cases across #{reachable.size} reachable roles in #{elapsed.round(4)}s, #{work}"
  end
end
