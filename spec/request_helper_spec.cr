require "spec"
require "./request_helper"

private VERBS = %w(GET HEAD OPTIONS TRACE CONNECT POST PUT PATCH DELETE)
private PATHS = ["/", "/login", "/login?next=%2Fprofile", "/login/", "/login/new", "/logins", "/Login", "/logout"]

# Sends to an app that answers, or to one that fails before it answers.
private class ScriptedVisitor
  include RequestHelper

  def initialize(@fails : Bool = false)
  end

  private def handler : HTTP::Handler::HandlerProc
    fails = @fails
    ->(context : HTTP::Server::Context) : Nil {
      raise IO::Error.new("the app is down") if fails
      context.response.status_code = 204
    }
  end
end

private def sent_by(&) : {UInt32, UInt32}
  before = RequestHelper.sent
  yield
  {RequestHelper.sent.requests - before.requests, RequestHelper.sent.sign_ins - before.sign_ins}
end

describe SentRequests do
  it "adds one request for every verb and path, and one try for a form posted to /login" do
    sent = SentRequests.new
    requests = tries = 0_u32
    [nil, "session=abc"].each do |cookie|
      VERBS.each do |verb|
        PATHS.each do |path|
          headers = cookie ? HTTP::Headers{"Cookie" => cookie} : nil
          sent = sent.plus(HTTP::Request.new(verb, path, headers))
          requests += 1_u32
          tries += 1_u32 if verb == "POST" && {"/login", "/login?next=%2Fprofile"}.includes?(path)
          {verb, path, sent}.should eq({verb, path, SentRequests.new(requests, tries)})
        end
      end
    end
    {requests, tries}.should eq({144_u32, 4_u32})
  end

  it "counts up to the largest value of its type and refuses to start again at zero" do
    max = UInt32::MAX
    sign_in = HTTP::Request.new("POST", "/login")
    page = HTTP::Request.new("GET", "/login")
    SentRequests.new(0_u32, 0_u32).plus(sign_in).should eq(SentRequests.new(1_u32, 1_u32))
    SentRequests.new(1_u32, 1_u32).plus(sign_in).should eq(SentRequests.new(2_u32, 2_u32))
    SentRequests.new(max - 1_u32, max - 1_u32).plus(sign_in).should eq(SentRequests.new(max, max))
    SentRequests.new(0_u32, max).plus(page).should eq(SentRequests.new(1_u32, max))
    expect_raises(OverflowError, "Arithmetic overflow") { SentRequests.new(max, 0_u32).plus(page) }
    expect_raises(OverflowError, "Arithmetic overflow") { SentRequests.new(0_u32, max).plus(sign_in) }
  end
end

describe RequestHelper do
  {% for verb in %w(get head options trace connect post put patch delete) %}
    it "counts a request sent with {{verb.id}} once" do
      visitor = ScriptedVisitor.new
      sent_by { visitor.{{verb.id}}("/login") }.should eq({1_u32, {{verb == "post" ? 1 : 0}}_u32})
      sent_by { visitor.{{verb.id}}("/profile") }.should eq({1_u32, 0_u32})
    end
  {% end %}

  it "counts a request whose answer never comes" do
    visitor = ScriptedVisitor.new(fails: true)
    sent_by do
      expect_raises(IO::Error, "the app is down") { visitor.post("/login") }
    end.should eq({1_u32, 1_u32})
  end
end
