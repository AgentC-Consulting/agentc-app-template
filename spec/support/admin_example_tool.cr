require "../spec_helper"

# Admin-only MCP tool fixture shared by registry and controller specs.
class AdminExampleTool < McpTools::UserProfileTool
  # Requires an administrator for this fixture.
  def permission : AccessRules::Permission
    AccessRules::Permission::Admin
  end

  # Returns metadata naming the admin-restricted fixture tool.
  def metadata : McpTools::Metadata
    McpTools::Metadata.new("admin_example", "Admin fixture", MCProtocol::ToolInputSchema.new)
  end
end
