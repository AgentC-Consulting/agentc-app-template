class Authenticated::McpToolsController < Authenticated::BaseAuthenticatedController
  record Catalog, user_id : Int64, username : String, tools : Array(McpTools::Metadata) do
    include JSON::Serializable
  end

  record History, user_id : Int64 do
    include JSON::Serializable
    getter executions = [] of String
    getter message = "Tool history tracking not yet implemented"
  end

  record Configurations, user_id : Int64 do
    include JSON::Serializable
    getter configurations = {} of String => String
    getter message = "User tool configurations not yet implemented"
  end

  def list : String
    user = current_user
    catalog = Catalog.new(account_id, user.email, McpTools::TOOLS.list_tools_for_user(user))
    respond_with { json catalog.to_json }
  end

  def execute : String
    user = current_user
    tool = McpTools::TOOLS.lookup(params[:name], user)
    unless tool
      return respond_with(403) { json McpTools::Refusal.new("You don't have permission to execute this tool").to_json }
    end

    input = McpTools::ToolRequest.from_json(request.read_document_body)
    result = tool.execute(input, user)
    Log.info { "Executed MCP tool #{tool.metadata.name}" }
    respond_with { json result }
  rescue JSON::ParseException
    respond_with(422) { json McpTools::Refusal.new("Invalid tool request").to_json }
  end

  def history : String
    respond_with { json History.new(account_id).to_json }
  end

  def configurations : String
    respond_with { json Configurations.new(account_id).to_json }
  end

  private def account_id : Int64
    current_user.id || raise Amber::Exceptions::Forbidden.new("User authentication required")
  end
end
