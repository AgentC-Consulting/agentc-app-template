require "spec"
require "./request_helper"

private MAX = UInt32::MAX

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

private def sent_by(& : ->) : SentRequests
  before = RequestHelper.sent
  yield
  RequestHelper.sent - before
end

describe SentRequests do
  it "starts with no request and no sign-in" do
    SentRequests.new.should eq(SentRequests.new(0_u32, 0_u32))
  end

  describe "#+" do
    it "adds the requests to the requests and the sign-ins to the sign-ins" do
      (SentRequests.new(5_u32, 2_u32) + SentRequests.new(30_u32, 10_u32)).should eq(SentRequests.new(35_u32, 12_u32))
    end

    context "at the boundary of its type" do
      it "counts up to the largest value" do
        (SentRequests.new(MAX - 1_u32, MAX - 1_u32) + SentRequests.new(1_u32, 1_u32)).should eq(SentRequests.new(MAX, MAX))
        (SentRequests.new(MAX, 0_u32) + SentRequests.new(0_u32, MAX)).should eq(SentRequests.new(MAX, MAX))
      end
    end

    context "just past the boundary of its type" do
      it "refuses to start again at zero" do
        full = SentRequests.new(MAX, MAX)
        {SentRequests.new(requests: 1_u32), SentRequests.new(sign_ins: 1_u32)}.each do |one|
          expect_raises(OverflowError, "Arithmetic overflow") { full + one }
        end
      end
    end
  end

  describe "#-" do
    it "takes the requests from the requests and the sign-ins from the sign-ins" do
      (SentRequests.new(35_u32, 12_u32) - SentRequests.new(30_u32, 10_u32)).should eq(SentRequests.new(5_u32, 2_u32))
    end

    context "at the boundary of two equal counts" do
      it "gives zero" do
        {SentRequests.new, SentRequests.new(1_u32, 1_u32), SentRequests.new(MAX, MAX)}.each do |sent|
          (sent - sent).should eq(SentRequests.new)
        end
      end
    end

    context "just past the boundary of two equal counts" do
      it "refuses to go below zero" do
        two = SentRequests.new(2_u32, 2_u32)
        {SentRequests.new(3_u32, 2_u32), SentRequests.new(2_u32, 3_u32)}.each do |more|
          expect_raises(OverflowError, "Arithmetic overflow") { two - more }
        end
      end
    end
  end
end

describe RequestHelper do
  describe ".count_request" do
    it "counts every request of a visitor" do
      visitor = ScriptedVisitor.new
      sent_by { 3.times { visitor.get("/") } }.should eq(SentRequests.new(3_u32, 0_u32))
    end

    {% for verb in %w(get head options trace connect post put patch delete) %}
      it "counts a request sent with {{verb.id}} once, whatever its address" do
        visitor = ScriptedVisitor.new
        sent_by { visitor.{{verb.id}}("/login") }.should eq(SentRequests.new(1_u32, 0_u32))
        sent_by { visitor.{{verb.id}}("/profile") }.should eq(SentRequests.new(1_u32, 0_u32))
      end
    {% end %}

    context "at the boundary of a request" do
      it "counts nothing while no request is sent" do
        sent_by { ScriptedVisitor.new }.should eq(SentRequests.new)
      end
    end

    context "just past the boundary of a request" do
      it "counts a request whose answer never comes" do
        visitor = ScriptedVisitor.new(fails: true)
        sent_by do
          expect_raises(IO::Error, "the app is down") { visitor.post("/login") }
        end.should eq(SentRequests.new(1_u32, 0_u32))
      end
    end
  end

  # collar: none, it always adds one; the largest count is in SentRequests#+
  describe ".count_sign_in" do
    it "adds one sign-in and no request" do
      sent_by { RequestHelper.count_sign_in }.should eq(SentRequests.new(0_u32, 1_u32))
      sent_by { 3.times { RequestHelper.count_sign_in } }.should eq(SentRequests.new(0_u32, 3_u32))
    end
  end
end
