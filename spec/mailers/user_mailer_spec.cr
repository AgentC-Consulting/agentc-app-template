require "../spec_helper"

describe UserMailer do
  before_each { Amber::Mailer::MemoryAdapter.clear }

  describe "#welcome_email" do
    it "delivers an escaped greeting to a single recipient per message" do
      mailer = UserMailer.new
      mailer.welcome_email("one@example.com", "One").is_successful.should be_true
      mailer.welcome_email("two@example.com", "<Two>").is_successful.should be_true
      message = Amber::Mailer::MemoryAdapter.deliveries.last
      message.to.should eq(["two@example.com"])
      message.html_body.to_s.should contain("&lt;Two&gt;")
    end
    context "at the boundary" do
      it "delivers to a one-character local part" do
        result = UserMailer.new.welcome_email("a@example.com", "A")
        result.is_successful.should be_true
        Amber::Mailer::MemoryAdapter.count.should eq(1)
      end
    end
    context "just past the boundary" do
      it "refuses an address without a local part and reports the address error" do
        ["@example.com", "missing-at-sign"].each do |invalid_address|
          result = UserMailer.new.welcome_email(invalid_address, "A")
          result.is_successful.should be_false
          result.error.to_s.should contain("is not one address of the form name@domain")
          Amber::Mailer::MemoryAdapter.count.should eq(0)
        end
      end
    end
  end

  describe "#password_reset_email" do
    it "encodes the reset token in the message" do
      UserMailer.new.password_reset_email("reader@example.com", "Pat", "a&b").is_successful.should be_true
      Amber::Mailer::MemoryAdapter.deliveries.last.html_body.to_s.should contain("/reset-password?token=a%26b")
    end
    context "at the boundary" do
      it "delivers to a one-character local part" do
        result = UserMailer.new.password_reset_email("a@example.com", "A", "a")
        result.is_successful.should be_true
        Amber::Mailer::MemoryAdapter.count.should eq(1)
      end
    end
    context "just past the boundary" do
      it "refuses an address without a local part and reports the address error" do
        ["@example.com", "missing-at-sign"].each do |invalid_address|
          result = UserMailer.new.password_reset_email(invalid_address, "A", "a")
          result.is_successful.should be_false
          result.error.to_s.should contain("is not one address of the form name@domain")
          Amber::Mailer::MemoryAdapter.count.should eq(0)
        end
      end
    end
  end

  describe "#verification_email" do
    it "encodes the verification token in the message" do
      UserMailer.new.verification_email("reader@example.com", "Pat", "a&b").is_successful.should be_true
      Amber::Mailer::MemoryAdapter.deliveries.last.html_body.to_s.should contain("/verify?token=a%26b")
    end
    context "at the boundary" do
      it "delivers to a one-character local part" do
        result = UserMailer.new.verification_email("a@example.com", "A", "a")
        result.is_successful.should be_true
        Amber::Mailer::MemoryAdapter.count.should eq(1)
      end
    end
    context "just past the boundary" do
      it "refuses an address without a local part and reports the address error" do
        ["@example.com", "missing-at-sign"].each do |invalid_address|
          result = UserMailer.new.verification_email(invalid_address, "A", "a")
          result.is_successful.should be_false
          result.error.to_s.should contain("is not one address of the form name@domain")
          Amber::Mailer::MemoryAdapter.count.should eq(0)
        end
      end
    end
  end
end
