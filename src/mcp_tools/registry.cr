require "mcprotocol"

module McpTools
  record Metadata, name : String, description : String, parameters : MCProtocol::ToolInputSchema do
    include JSON::Serializable
  end

  struct ToolRequest
    include JSON::Serializable
    getter action : String = ""
  end

  record Refusal, error : String do
    include JSON::Serializable
    getter success : Bool = false
  end

  abstract class BaseTool
    abstract def metadata : Metadata
    abstract def execute(input : ToolRequest, user : CurrentUser) : String
  end

  # Registration finishes at boot. Both routes use the same permission check.
  class Registry
    @tools = {} of String => BaseTool

    def register(tool : BaseTool) : Nil
      @tools[tool.metadata.name] = tool
    end

    def list_tools_for_user(user : CurrentUser) : Array(Metadata)
      @tools.values.map(&.metadata).select { |tool| allowed?(tool.name, user) }
    end

    def lookup(tool_name : String, user : CurrentUser) : BaseTool?
      @tools[tool_name]? if allowed?(tool_name, user)
    end

    private def allowed?(tool_name : String, user : CurrentUser) : Bool
      user.is_a?(Users::Admin) || !tool_name.includes?("admin")
    end
  end

  TOOLS = Registry.new
end
