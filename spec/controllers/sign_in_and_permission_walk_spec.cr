require "./spec_helper"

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

private def expected_email_for(role : AccessRules::Role) : String
  role.admin? ? ADMIN_EMAIL : REGULAR_EMAIL
end

private def other_email_for(role : AccessRules::Role) : String
  role.admin? ? REGULAR_EMAIL : ADMIN_EMAIL
end

private def check_non_mutating_moves(visitor : SessionVisitor, state : AccessRules::Role) : UInt32
  cases = 0_u32

  # Move: open public pages.
  AccessRules::PUBLIC_PAGES.each do |path|
    response = visitor.visit(path)
    cases += 1_u32
    assert_rule(response.status_code == 200, "public pages stay open", "state=#{state} path=#{path} status=#{response.status_code}")
  end

  # Move: open private pages.
  AccessRules::PRIVATE_PAGES.each do |path|
    accept = path == "/mcp/tools" ? "application/json" : "text/html"
    response = visitor.visit(path, accept)
    cases += 1_u32
    expected_allowed = state.regular? || state.admin?
    assert_rule(
      AccessRules.private_page_allowed?(state) == expected_allowed,
      AccessRules::RULE_ANONYMOUS_PRIVATE_PAGES,
      "state=#{state} declaration disagreed with expected_allowed=#{expected_allowed}"
    )
    if expected_allowed
      assert_rule(
        response.status_code == 200 && response.body.includes?(expected_email_for(state)) && !response.body.includes?(other_email_for(state)),
        AccessRules::RULE_OWN_ACCOUNT_ONLY,
        "state=#{state} path=#{path} status=#{response.status_code}"
      )
    else
      assert_rule(
        response.status_code == 302 && response.headers["Location"]? == "/login",
        AccessRules::RULE_ANONYMOUS_PRIVATE_PAGES,
        "state=#{state} path=#{path} status=#{response.status_code} location=#{response.headers["Location"]?.inspect}"
      )
    end
  end

  # Move: tool catalog and tool calls.
  if state.regular? || state.admin?
    catalog = visitor.visit("/mcp/tools", "application/json")
    cases += 1_u32
    admin_listed = catalog.body.includes?("admin_example")
    expected_admin_permission = state.admin?
    assert_rule(
      AccessRules.tool_allowed?("admin_example", state) == expected_admin_permission && admin_listed == expected_admin_permission,
      AccessRules::RULE_PERMISSION_REFUSED,
      "state=#{state} catalog listed admin_example=#{admin_listed}"
    )

    update_resp = visitor.execute("user_profile", %({"action":"update"}))
    cases += 1_u32
    assert_rule(
      update_resp.status_code == 200 && update_resp.body.includes?("Profile updates require editable profile fields"),
      AccessRules::RULE_PERMISSION_REFUSED,
      "state=#{state} user_profile update body=#{update_resp.body}"
    )

    unknown_resp = visitor.execute("user_profile", %({"action":"other"}))
    cases += 1_u32
    assert_rule(
      unknown_resp.status_code == 200 && unknown_resp.body.includes?("Expected action get"),
      AccessRules::RULE_PERMISSION_REFUSED,
      "state=#{state} user_profile other body=#{unknown_resp.body}"
    )
  end

  {"user_profile", "admin_example", "missing"}.each do |tool_name|
    response = visitor.execute(tool_name, %({"action":"get"}))
    cases += 1_u32
    permitted = case tool_name
                when "user_profile"  then state.regular? || state.admin?
                when "admin_example" then state.admin?
                else                      false
                end
    if state.anonymous?
      assert_rule(
        response.status_code == 302 && response.headers["Location"]? == "/login",
        AccessRules::RULE_PERMISSION_REFUSED,
        "state=#{state} tool=#{tool_name} status=#{response.status_code}"
      )
    elsif permitted
      assert_rule(
        response.status_code == 200 && response.body.includes?(expected_email_for(state)) && !response.body.includes?(other_email_for(state)),
        AccessRules::RULE_OWN_ACCOUNT_ONLY,
        "state=#{state} tool=#{tool_name} status=#{response.status_code} body=#{response.body}"
      )
    else
      assert_rule(
        response.status_code == 403 && response.body.includes?("You don't have permission to execute this tool") && response.body.includes?(%("success":false)),
        AccessRules::RULE_PERMISSION_REFUSED,
        "state=#{state} tool=#{tool_name} status=#{response.status_code} body=#{response.body}"
      )
    end
  end

  # Move: wrong password and short password (must leave state unchanged).
  [
    {AccessRules::Move::WrongPassword, REGULAR_EMAIL, WRONG_PASS, "text/html"},
    {AccessRules::Move::WrongPassword, ADMIN_EMAIL, WRONG_PASS, "application/json"},
    {AccessRules::Move::ShortPassword, SHORT_EMAIL, SHORT_PASS, "text/html"},
  ].each do |move, email, password, accept|
    response = visitor.sign_in("email=#{URI.encode_www_form(email)}&password=#{password}", accept: accept)
    cases += 1_u32
    expected_next = AccessRules.next_role(state, move)
    if accept == "application/json"
      assert_rule(
        response.status_code == 200 && response.body == %({"redirect_url":"/login"}),
        AccessRules::RULE_RIGHT_PASSWORD,
        "state=#{state} move=#{move} json body=#{response.body}"
      )
    else
      assert_rule(
        response.status_code == 302 && response.headers["Location"]? == "/login",
        AccessRules::RULE_RIGHT_PASSWORD,
        "state=#{state} move=#{move} html status=#{response.status_code} location=#{response.headers["Location"]?.inspect}"
      )
    end
    actual_role = observed_role(visitor)
    assert_rule(
      actual_role == expected_next,
      AccessRules::RULE_RIGHT_PASSWORD,
      "state=#{state} move=#{move} email=#{email} expected=#{expected_next} got=#{actual_role}"
    )
  end

  cases
end

private def check_right_password(visitor : SessionVisitor, from : AccessRules::Role, move : AccessRules::Move, email : String, accept : String) : UInt32
  response = visitor.sign_in("email=#{URI.encode_www_form(email)}&password=#{RIGHT_PASS}", accept: accept)
  expected_next = AccessRules.next_role(from, move)
  if accept == "application/json"
    assert_rule(
      response.status_code == 200 && response.body == %({"redirect_url":"/dashboard"}),
      AccessRules::RULE_RIGHT_PASSWORD,
      "from=#{from} move=#{move} json body=#{response.body}"
    )
  else
    assert_rule(
      response.status_code == 302 && response.headers["Location"]? == "/dashboard",
      AccessRules::RULE_RIGHT_PASSWORD,
      "from=#{from} move=#{move} html status=#{response.status_code} location=#{response.headers["Location"]?.inspect}"
    )
  end
  actual_role = observed_role(visitor)
  assert_rule(
    actual_role == expected_next,
    AccessRules::RULE_RIGHT_PASSWORD,
    "from=#{from} move=#{move} expected=#{expected_next} got=#{actual_role}"
  )
  1_u32
end

private def check_sign_out(visitor : SessionVisitor, from : AccessRules::Role) : UInt32
  cases = 0_u32
  logout = visitor.visit("/logout")
  cases += 1_u32
  expected_location = from.anonymous? ? "/login" : "/"
  assert_rule(
    logout.status_code == 302 && logout.headers["Location"]? == expected_location,
    AccessRules::RULE_SIGN_OUT_PRIVATE_PAGES,
    "from=#{from} logout status=#{logout.status_code} location=#{logout.headers["Location"]?.inspect}"
  )

  AccessRules::PRIVATE_PAGES.each do |path|
    after_logout = visitor.visit(path)
    cases += 1_u32
    assert_rule(
      after_logout.status_code == 302 && after_logout.headers["Location"]? == "/login",
      AccessRules::RULE_SIGN_OUT_PRIVATE_PAGES,
      "from=#{from} after logout path=#{path} status=#{after_logout.status_code} location=#{after_logout.headers["Location"]?.inspect}"
    )
  end

  cases
end

describe "Sign-in and permission state-machine walk" do
  it "walks every move from every reachable state and proves all plain-word rules" do
    regular = TestHelpers.create_regular_user(REGULAR_EMAIL, RIGHT_PASS)
    admin = TestHelpers.create_admin_user(ADMIN_EMAIL, RIGHT_PASS)
    TestHelpers.create_regular_user(SHORT_EMAIL, SHORT_PASS)
    admin.id.should eq(regular.id)

    reachable = AccessRules.reachable_roles
    reachable.should eq([AccessRules::Role::Anonymous, AccessRules::Role::Regular, AccessRules::Role::Admin])

    cases = 0_u32
    started_at = Time.instant

    # State 1: Anonymous -> non-mutating moves, sign out, right regular, right admin.
    visitor = SessionVisitor.new
    cases += check_non_mutating_moves(visitor, AccessRules::Role::Anonymous)
    cases += check_sign_out(visitor, AccessRules::Role::Anonymous)
    cases += check_right_password(visitor, AccessRules::Role::Anonymous, AccessRules::Move::RightRegularPassword, REGULAR_EMAIL, "text/html")

    # State 2: Regular (reached from Anonymous) -> non-mutating moves, right regular, right admin.
    cases += check_non_mutating_moves(visitor, AccessRules::Role::Regular)
    cases += check_right_password(visitor, AccessRules::Role::Regular, AccessRules::Move::RightRegularPassword, REGULAR_EMAIL, "text/html")
    cases += check_right_password(visitor, AccessRules::Role::Regular, AccessRules::Move::RightAdminPassword, ADMIN_EMAIL, "application/json")

    # State 3: Admin (reached from Regular) -> non-mutating moves, right admin, right regular, sign out from Regular.
    cases += check_non_mutating_moves(visitor, AccessRules::Role::Admin)
    cases += check_right_password(visitor, AccessRules::Role::Admin, AccessRules::Move::RightAdminPassword, ADMIN_EMAIL, "application/json")
    cases += check_right_password(visitor, AccessRules::Role::Admin, AccessRules::Move::RightRegularPassword, REGULAR_EMAIL, "text/html")
    cases += check_sign_out(visitor, AccessRules::Role::Regular)

    # Remaining transitions: Anonymous -> Admin (JSON) -> SignOut from Admin.
    cases += check_right_password(visitor, AccessRules::Role::Anonymous, AccessRules::Move::RightAdminPassword, ADMIN_EMAIL, "application/json")
    cases += check_sign_out(visitor, AccessRules::Role::Admin)

    elapsed = (Time.instant - started_at).total_seconds
    elapsed.should be < 30.0
    STDERR.printf("  [proof:SignInAndPermission] %d cases across %d reachable states in %.4fs\n", cases, reachable.size, elapsed)
  end
end
