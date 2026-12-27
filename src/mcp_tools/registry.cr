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

  # Maps the authenticated account to its access role.
  def self.role_for(user : CurrentUser) : AccessRules::Role
    user.is_a?(Users::Admin) ? AccessRules::Role::Admin : AccessRules::Role::Regular
  end

  # Base interface implemented by every registered MCP tool.
  abstract class BaseTool
    # Returns the tool's name, description, and input schema.
    abstract def metadata : Metadata

    # Declares the permission required for discovery and execution.
    abstract def permission : AccessRules::Permission

    # Executes the tool for *input* on behalf of the authenticated *user*.
    abstract def execute(input : ToolRequest, user : CurrentUser) : String
  end

  # Carries a lookup verdict and exposes the tool only on success.
  record Lookup, outcome : AccessRules::ToolOutcome, tool : BaseTool?

  # Holds registered MCP tools and enforces role-based access checks.
  #
  # Registration finishes at boot. Both catalog listing and execution use the
  # same permission check from `AccessRules.decide_tool`.
  class Registry
    @tools = {} of String => BaseTool

    # Registers *tool* under its `metadata.name`.
    def register(tool : BaseTool) : Nil
      @tools[tool.metadata.name] = tool
    end

    # Returns metadata for every registered tool that *user* is allowed to invoke.
    def list_tools_for_user(user : CurrentUser) : Array(Metadata)
      @tools.values.select { |tool| AccessRules.decide_tool(McpTools.role_for(user), tool.permission, "get").done? }.map(&.metadata)
    end

    # Checks access before reading a request body and distinguishes absent tools.
    def resolve(tool_name : String, user : CurrentUser) : Lookup
      tool = @tools[tool_name]?
      outcome = AccessRules.decide_tool(McpTools.role_for(user), tool.try(&.permission), "get")
      Lookup.new(outcome, outcome.done? ? tool : nil)
    end

    # Returns the named tool only when the account has access.
    def lookup(tool_name : String, user : CurrentUser) : BaseTool?
      resolve(tool_name, user).tool
    end
  end

  # Process-wide MCP tool registry populated during application boot.
  TOOLS = Registry.new
end
