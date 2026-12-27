require "spec"
require "../../src/domain/access_rules"

describe AccessRules do
  describe ".password_long_enough?" do
    it "accepts passwords meeting the minimum length" do
      AccessRules.password_long_enough?("abcdefgh").should be_true
    end

    context "at the boundary" do
      it "accepts a six-character password" do
        AccessRules.password_long_enough?("abcdef").should be_true
      end
    end

    context "just past the boundary" do
      it "refuses a five-character password" do
        AccessRules.password_long_enough?("abcde").should be_false
      end
    end
  end

  describe ".credentials_acceptable?" do
    it "accepts non-blank email and six-character password" do
      AccessRules.credentials_acceptable?("user@example.com", "abcdef").should be_true
    end

    context "at the boundary" do
      it "accepts a one-character email with a six-character password" do
        AccessRules.credentials_acceptable?("a", "abcdef").should be_true
      end
    end

    context "just past the boundary" do
      it "refuses blank email or five-character password" do
        AccessRules.credentials_acceptable?("   ", "abcdef").should be_false
        AccessRules.credentials_acceptable?("user@example.com", "abcde").should be_false
      end
    end
  end

  describe ".role_from_session" do
    it "maps stored session role strings" do
      AccessRules.role_from_session("regular").should eq(AccessRules::Role::Regular)
      AccessRules.role_from_session("admin").should eq(AccessRules::Role::Admin)
    end

    context "at the boundary" do
      it "maps nil to anonymous" do
        AccessRules.role_from_session(nil).should eq(AccessRules::Role::Anonymous)
      end
    end

    context "just past the boundary" do
      it "refuses unknown role strings by treating them as anonymous" do
        AccessRules.role_from_session("superuser").should eq(AccessRules::Role::Anonymous)
        AccessRules.role_from_session("superuser").should_not eq(AccessRules::Role::Admin)
      end
    end
  end

  describe ".session_user_type" do
    it "maps regular and admin roles to session strings" do
      AccessRules.session_user_type(AccessRules::Role::Regular).should eq("regular")
      AccessRules.session_user_type(AccessRules::Role::Admin).should eq("admin")
    end

    context "at the boundary" do
      it "maps regular to regular" do
        AccessRules.session_user_type(AccessRules::Role::Regular).should eq("regular")
      end
    end

    context "just past the boundary" do
      it "returns an empty string for anonymous" do
        AccessRules.session_user_type(AccessRules::Role::Anonymous).should be_empty
      end
    end
  end

  describe ".private_page_allowed?" do
    it "permits signed-in roles" do
      AccessRules.private_page_allowed?(AccessRules::Role::Regular).should be_true
      AccessRules.private_page_allowed?(AccessRules::Role::Admin).should be_true
    end

    context "at the boundary" do
      it "permits regular users" do
        AccessRules.private_page_allowed?(AccessRules::Role::Regular).should be_true
      end
    end

    context "just past the boundary" do
      it "refuses anonymous visitors" do
        AccessRules.private_page_allowed?(AccessRules::Role::Anonymous).should be_false
      end
    end
  end

  describe "#valid?" do
    it "accepts a verdict without field errors" do
      AccessRules::LoginVerdict.new(nil, nil).valid?.should be_true
    end

    context "at the boundary" do
      it "accepts the first valid password length after correction" do
        AccessRules.validate_login("a@b.c", "123456").valid?.should be_true
      end
    end

    context "just past the boundary" do
      it "refuses either field error alone and both together" do
        AccessRules::LoginVerdict.new("Invalid email format", nil).valid?.should be_false
        AccessRules::LoginVerdict.new(nil, "Password is required").valid?.should be_false
        AccessRules.validate_login("", "").valid?.should be_false
      end
    end
  end

  describe ".validate_login" do
    it "reports both missing fields" do
      result = AccessRules.validate_login("", "")
      result.email_error.should eq("Email is required")
      result.password_error.should eq("Password is required")
    end

    context "at the boundary" do
      it "accepts the shortest example with six characters" do
        AccessRules.validate_login("a@b.c", "abcdef").valid?.should be_true
      end
    end

    context "just past the boundary" do
      it "reports a missing domain and a short password independently" do
        result = AccessRules.validate_login("user@", "abcde")
        result.valid?.should be_false
        result.email_error.should eq("Invalid email format")
        result.password_error.should eq("Password must be at least 6 characters")
      end
    end
  end

  describe ".decide_tool" do
    it "admits registered shared tools and distinguishes unimplemented updates" do
      AccessRules.decide_tool(:regular, :signed_in, "get").should eq(AccessRules::ToolOutcome::Done)
      AccessRules.decide_tool(:regular, :signed_in, "update").should eq(AccessRules::ToolOutcome::NotBuiltYet)
    end

    context "at the boundary" do
      it "admits an administrator for an admin tool" do
        AccessRules.decide_tool(:admin, :admin, "get").should eq(AccessRules::ToolOutcome::Done)
      end
    end

    context "just past the boundary" do
      it "checks session, registration and permission before dispatching actions" do
        AccessRules.decide_tool(:regular, nil, "get").done?.should be_false
        ["get", "update", "gets", ""].each do |action|
          AccessRules.decide_tool(:anonymous, nil, action).should eq(AccessRules::ToolOutcome::SignedOut)
          AccessRules.decide_tool(:anonymous, :signed_in, action).should eq(AccessRules::ToolOutcome::SignedOut)
          AccessRules.decide_tool(:regular, :admin, action).should eq(AccessRules::ToolOutcome::Refused)
          AccessRules.decide_tool(:admin, nil, action).should eq(AccessRules::ToolOutcome::NotFound)
        end
        AccessRules.decide_tool(:regular, :signed_in, "gets").should eq(AccessRules::ToolOutcome::BadRequest)
        AccessRules.decide_tool(:regular, :signed_in, "").should eq(AccessRules::ToolOutcome::BadRequest)
      end
    end
  end

  describe ".next_role" do
    it "transitions roles for sign-in and sign-out moves" do
      AccessRules.next_role(AccessRules::Role::Anonymous, AccessRules::Move::RightRegularPassword).should eq(AccessRules::Role::Regular)
      AccessRules.next_role(AccessRules::Role::Regular, AccessRules::Move::RightAdminPassword).should eq(AccessRules::Role::Admin)
      AccessRules.next_role(AccessRules::Role::Admin, AccessRules::Move::SignOut).should eq(AccessRules::Role::Anonymous)
    end

    context "at the boundary" do
      it "keeps the current role on non-session moves" do
        AccessRules.next_role(AccessRules::Role::Regular, AccessRules::Move::CallSharedTool).should eq(AccessRules::Role::Regular)
      end
    end

    context "just past the boundary" do
      it "never elevates a role on a wrong or short password" do
        AccessRules.next_role(AccessRules::Role::Anonymous, AccessRules::Move::WrongPassword).should eq(AccessRules::Role::Anonymous)
        AccessRules.next_role(AccessRules::Role::Anonymous, AccessRules::Move::ShortPassword).should_not eq(AccessRules::Role::Regular)
        AccessRules.next_role(AccessRules::Role::Regular, AccessRules::Move::WrongPassword).should_not eq(AccessRules::Role::Admin)
      end
    end
  end

  describe ".reachable_roles" do
    it "discovers anonymous, regular, and admin from anonymous" do
      AccessRules.reachable_roles.should eq([AccessRules::Role::Anonymous, AccessRules::Role::Regular, AccessRules::Role::Admin])
    end

    context "at the boundary" do
      it "starts from anonymous" do
        AccessRules.reachable_roles.first.should eq(AccessRules::Role::Anonymous)
      end
    end

    context "just past the boundary" do
      it "contains no duplicate roles" do
        roles = AccessRules.reachable_roles
        roles.uniq.size.should eq(roles.size)
        roles.size.should_not eq(0)
      end
    end
  end
end
