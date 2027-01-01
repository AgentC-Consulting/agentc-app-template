require "./spec_helper"

# One way a visitor sends requests, and what it has to add to the two counts.
private record WayToSend, name : String, requests : UInt8, sign_ins : UInt8, action : Proc(SessionVisitor, Nil)

private PAGE_HEADERS = HTTP::Headers{"Accept" => "text/html", "Host" => "localhost"}
private WRONG_LOGIN  = "email=nobody%40example.com&password=abcdef"
private RIGHT_LOGIN  = "email=test%40example.com&password=agentc-placeholder:regular"

private WAYS_TO_SEND = [
  WayToSend.new("a page", 1_u8, 0_u8, ->(visitor : SessionVisitor) : Nil { visitor.visit("/login") }),
  WayToSend.new("a page that redirects", 1_u8, 0_u8, ->(visitor : SessionVisitor) : Nil { visitor.visit("/profile") }),
  WayToSend.new("a refused sign-in, with the page that holds its token", 2_u8, 1_u8, ->(visitor : SessionVisitor) : Nil { visitor.sign_in(WRONG_LOGIN) }),
  WayToSend.new("a right sign-in, with the page that holds its token", 2_u8, 1_u8, ->(visitor : SessionVisitor) : Nil { visitor.sign_in(RIGHT_LOGIN) }),
  WayToSend.new("a tool, with the page that holds its token", 2_u8, 0_u8, ->(visitor : SessionVisitor) : Nil { visitor.execute("user_profile") }),
  WayToSend.new("a form posted directly and refused for its missing token", 1_u8, 1_u8, ->(visitor : SessionVisitor) : Nil { visitor.post("/login", PAGE_HEADERS, RIGHT_LOGIN) }),
  WayToSend.new("a page read directly", 1_u8, 0_u8, ->(visitor : SessionVisitor) : Nil { visitor.get("/login", PAGE_HEADERS) }),
  WayToSend.new("a sign-out", 1_u8, 0_u8, ->(visitor : SessionVisitor) : Nil { visitor.visit("/logout") }),
  WayToSend.new("a look at the session, which sends nothing", 0_u8, 0_u8, ->(visitor : SessionVisitor) : Nil { visitor.session_store }),
]

describe SessionVisitor do
  it "adds each way of sending to the count exactly once, for one visitor and for a new one each time" do
    TestHelpers.create_regular_user
    one_visitor = SessionVisitor.new
    one_visitor.visit("/login")
    sent = RequestHelper.sent
    WAYS_TO_SEND.each do |way|
      {one_visitor, SessionVisitor.new}.each do |visitor|
        way.action.call(visitor)
        sent = SentRequests.new(sent.requests + way.requests, sent.sign_ins + way.sign_ins)
        {way.name, RequestHelper.sent}.should eq({way.name, sent})
      end
    end
  end
end
