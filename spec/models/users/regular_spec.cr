require "../../spec_helper"

describe Users::Regular do
  describe ".find_by_email" do
    it "persists a unique address and refuses an empty or duplicate address" do
      user = Users::Regular.new
      user.valid?.should be_false
      user.errors[:email].should eq(["is required"])
      user.email = "reader@example.com"
      user.password = TestHelpers::SIX_CHARACTERS
      user.save!.should be_true
      Users::Regular.find_by_email(user.email).should eq(user)
      Users::Regular.find_by_email("missing@example.com").should be_nil
      duplicate = Users::Regular.new
      duplicate.email = user.email
      duplicate.valid?.should be_false
      duplicate.errors[:email].should eq(["must be unique"])
      user.valid?.should be_true
    end
    context "at the boundary" do
      it "finds the saved email" do
        user = TestHelpers.create_regular_user("r@example.com", TestHelpers::SIX_CHARACTERS)
        Users::Regular.find_by_email("r@example.com").should eq(user)
      end
    end
    context "just past the boundary" do
      it "does not match a prefix" do
        TestHelpers.create_regular_user("r@example.com", TestHelpers::SIX_CHARACTERS)
        Users::Regular.find_by_email("r@example.co").should be_nil
      end
    end
  end

  describe "#authenticate" do
    it "requires a digest and an exact password match" do
      user = Users::Regular.new
      user.authenticate(TestHelpers::SIX_CHARACTERS).should be_nil
      user.email = "reader@example.com"
      user.password = TestHelpers::SIX_CHARACTERS
      user.save!
      user.authenticate(TestHelpers::SIX_CHARACTERS).should eq(user)
      user.authenticate("abcdeg").should be_nil
      user.authenticate("").should be_nil
    end
    context "at the boundary" do
      it "returns the matching account" do
        user = TestHelpers.create_regular_user("r@example.com", TestHelpers::SIX_CHARACTERS)
        user.authenticate(TestHelpers::SIX_CHARACTERS).should eq(user)
      end
    end
    context "just past the boundary" do
      it "rejects a missing character" do
        user = TestHelpers.create_regular_user("r@example.com", TestHelpers::SIX_CHARACTERS)
        user.authenticate("abcde").should be_nil
      end
    end
  end

  describe ".authenticate" do
    it "rejects an unknown email" do
      Users::Regular.authenticate("missing@example.com", TestHelpers::SIX_CHARACTERS).should be_nil
    end
    context "at the boundary" do
      it "looks up the exact credentials" do
        user = TestHelpers.create_regular_user("r@example.com", TestHelpers::SIX_CHARACTERS)
        Users::Regular.authenticate(user.email, TestHelpers::SIX_CHARACTERS).should eq(user)
      end
    end
    context "just past the boundary" do
      it "refuses one changed character" do
        user = TestHelpers.create_regular_user("r@example.com", TestHelpers::SIX_CHARACTERS)
        Users::Regular.authenticate(user.email, "abcdeg").should be_nil
      end
    end
  end
end
