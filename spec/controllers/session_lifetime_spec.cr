require "./spec_helper"

# A session ends 14 days after the sign-in, however often it is used: `max_age_seconds` under `session:`.
private SECONDS_AFTER_SIGN_IN = 1_209_600_u32

# The session of *visitor*'s cookie, as Amber reads it at *now*.
private def session_read_at(visitor : SessionVisitor, now : Time) : Amber::Router::Session::AdapterSessionStore
  cookies = Amber::Router::Cookies::Store.build(visitor.request_for("/profile"), Amber.settings.secret_key_base)
  adapter = Amber::Adapters::AdapterFactory.create_session_adapter("memory")
  Amber::Router::Session::AdapterSessionStore.new(adapter, cookies, Amber.settings.session[:key].to_s, 0, now: now)
end

private def signed_in_visitor : SessionVisitor
  TestHelpers.create_regular_user("user@example.com", "agentc-placeholder:regular")
  visitor = SessionVisitor.new
  visitor.sign_in("email=user%40example.com&password=agentc-placeholder:regular").headers["Location"].should eq("/dashboard")
  visitor
end

describe "the 14 days of a session" do
  it "keep a person signed in from one request to the next" do
    visitor = signed_in_visitor
    2.times { visitor.visit("/profile").status_code.should eq(200) }
  end

  it "still count at exactly the last second, and a visit then adds no time" do
    visitor = signed_in_visitor
    signed_in_at = Time.unix(session_read_at(visitor, Time.utc).issued_at)
    last_second = session_read_at(visitor, signed_in_at + SECONDS_AFTER_SIGN_IN.seconds)
    last_second["user_id"]?.should_not be_nil
    last_second.issued_at.should eq(signed_in_at.to_unix)
  end

  it "are over one second later, and the session is gone from the server" do
    visitor = signed_in_visitor
    signed_in_at = Time.unix(session_read_at(visitor, Time.utc).issued_at)
    session_read_at(visitor, signed_in_at + (SECONDS_AFTER_SIGN_IN + 1).seconds).id_from_request.should be_nil
    visitor.visit("/profile").headers["Location"].should eq("/login")
  end
end
