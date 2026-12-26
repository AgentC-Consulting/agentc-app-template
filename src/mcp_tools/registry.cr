require "mcprotocol"
require "../domain/access_rules"

# Registry and request/response types for authenticated MCP tools.
module McpTools
  # Serializable metadata describing a registered MCP tool.
  record Metadata, name : String, description : String, parameters : MCProtocol::ToolInputSchema do
    include JSON::Serializable
  end

  # Serializable request payload submitted to an MCP tool execution endpoint.
  struct ToolRequest
    include JSON::Serializable

    # Requested tool action name.
    getter action : String = ""
  end

  # Serializable error payload returned when an MCP tool call is refused.
  record Refusal, error : String do
    include JSON::Serializable

    # Always `false` for refusal responses.
    getter success : Bool = false
  end

  # Base interface implemented by every registered MCP tool.
  abstract class BaseTool
    # Returns the tool's name, description, and input schema.
    abstract def metadata : Metadata

    # Executes the tool for *input* on behalf of the authenticated *user*.
    abstract def execute(input : ToolRequest, user : CurrentUser) : String
  end

  # Holds registered MCP tools and enforces role-based access checks.
  #
  # Registration finishes at boot. Both catalog listing and execution use the
  # same permission check from `AccessRules.tool_allowed?`.
  class Registry
    @tools = {} of String => BaseTool

    # Registers *tool* under its `metadata.name`.
    def register(tool : BaseTool) : Nil
      @tools[tool.metadata.name] = tool
    end

    # Returns metadata for every registered tool that *user* is allowed to invoke.
    def list_tools_for_user(user : CurrentUser) : Array(Metadata)
      @tools.values.map(&.metadata).select { |tool| allowed?(tool.name, user) }
    end

    # Returns the registered tool named *tool_name* when *user* may invoke it, or `nil`.
    def lookup(tool_name : String, user : CurrentUser) : BaseTool?
      @tools[tool_name]? if allowed?(tool_name, user)
    end

    private def allowed?(tool_name : String, user : CurrentUser) : Bool
      role = user.is_a?(Users::Admin) ? AccessRules::Role::Admin : AccessRules::Role::Regular
      AccessRules.tool_allowed?(tool_name, role)
    end
  end

  # Process-wide MCP tool registry populated during application boot.
  TOOLS = Registry.new
end
