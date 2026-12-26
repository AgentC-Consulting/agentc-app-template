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

  describe ".tool_allowed?" do
    it "permits shared tools for regular users and admin tools for admins" do
      AccessRules.tool_allowed?("user_profile", AccessRules::Role::Regular).should be_true
      AccessRules.tool_allowed?("admin_example", AccessRules::Role::Admin).should be_true
    end

    context "at the boundary" do
      it "permits admin tools for admins" do
        AccessRules.tool_allowed?("admin_example", AccessRules::Role::Admin).should be_true
      end
    end

    context "just past the boundary" do
      it "refuses admin tools for regular users and all tools for anonymous visitors" do
        AccessRules.tool_allowed?("admin_example", AccessRules::Role::Regular).should be_false
        AccessRules.tool_allowed?("user_profile", AccessRules::Role::Anonymous).should be_false
      end
    end
  end

  describe ".classify_tool_action" do
    it "classifies get and update actions" do
      AccessRules.classify_tool_action("get").should eq(AccessRules::ToolAction::Get)
      AccessRules.classify_tool_action("update").should eq(AccessRules::ToolAction::Update)
    end

    context "at the boundary" do
      it "accepts exact get" do
        AccessRules.classify_tool_action("get").should eq(AccessRules::ToolAction::Get)
      end
    end

    context "just past the boundary" do
      it "refuses unknown or empty actions as Unknown" do
        AccessRules.classify_tool_action("gets").should eq(AccessRules::ToolAction::Unknown)
        AccessRules.classify_tool_action("gets").should_not eq(AccessRules::ToolAction::Get)
        AccessRules.classify_tool_action("").should eq(AccessRules::ToolAction::Unknown)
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
