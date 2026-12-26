require "../spec_helper"
require "../support/admin_example_tool"

describe McpTools::Registry do
  describe "#register" do
    it "makes the tool available by name" do
      registry = McpTools::Registry.new
      user = Users::Regular.new
      registry.lookup("user_profile", user).should be_nil
      registry.register(McpTools::UserProfileTool.new)
      registry.lookup("user_profile", user).should be_a(McpTools::UserProfileTool)
    end

    context "at the boundary" do
      it "publishes a single entry on repeated registration" do
        registry = McpTools::Registry.new
        registry.register(AdminExampleTool.new)
        registry.register(AdminExampleTool.new)
        registry.list_tools_for_user(Users::Admin.new).size.should eq(1)
      end
    end

    context "just past the boundary" do
      it "keeps a new registry empty" do
        McpTools::Registry.new.list_tools_for_user(Users::Admin.new).should be_empty
      end
    end
  end

  describe "#lookup" do
    it "finds the shared profile tool registered at boot" do
      McpTools::TOOLS.lookup("user_profile", Users::Regular.new).should be_a(McpTools::UserProfileTool)
    end

    context "at the boundary" do
      it "finds the restricted tool for admins" do
        registry = McpTools::Registry.new
        registry.register(AdminExampleTool.new)
        registry.lookup("admin_example", Users::Admin.new).should be_a(AdminExampleTool)
      end
    end

    context "just past the boundary" do
      it "refuses a regular account and an unknown tool" do
        registry = McpTools::Registry.new
        registry.register(AdminExampleTool.new)
        registry.lookup("admin_example", Users::Regular.new).should be_nil
        registry.lookup("missing", Users::Admin.new).should be_nil
      end
    end
  end

  describe "#list_tools_for_user" do
    it "lists the profile tool" do
      McpTools::TOOLS.list_tools_for_user(Users::Regular.new).map(&.name).should contain("user_profile")
    end

    context "at the boundary" do
      it "lists restricted tools for an admin" do
        registry = McpTools::Registry.new
        registry.register(McpTools::UserProfileTool.new)
        registry.register(AdminExampleTool.new)
        registry.list_tools_for_user(Users::Admin.new).map(&.name).should contain("admin_example")
      end
    end

    context "just past the boundary" do
      it "hides restricted tools for regular users" do
        registry = McpTools::Registry.new
        registry.register(McpTools::UserProfileTool.new)
        registry.register(AdminExampleTool.new)
        registry.list_tools_for_user(Users::Regular.new).map(&.name).should_not contain("admin_example")
      end
    end
  end
end
