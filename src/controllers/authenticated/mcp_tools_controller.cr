# Exposes authenticated MCP tool discovery, execution, and placeholder endpoints.
class Authenticated::McpToolsController < Authenticated::BaseAuthenticatedController
  # Serializable catalog of MCP tools visible to the authenticated user.
  record Catalog, user_id : Int64, username : String, tools : Array(McpTools::Metadata) do
    include JSON::Serializable
  end

  # Serializable placeholder payload for MCP tool execution history.
  record History, user_id : Int64 do
    include JSON::Serializable

    # Recorded execution entries (empty until persistence is implemented).
    getter executions = [] of String

    # Human-readable notice explaining the placeholder status.
    getter message = "Tool history tracking not yet implemented"
  end

  # Serializable placeholder payload for user-specific MCP tool configurations.
  record Configurations, user_id : Int64 do
    include JSON::Serializable

    # Stored configuration map (empty until persistence is implemented).
    getter configurations = {} of String => String

    # Human-readable notice explaining the placeholder status.
    getter message = "User tool configurations not yet implemented"
  end

  # Lists the registered MCP tools the signed-in user is permitted to invoke.
  def list : String
    user = current_user
    catalog = Catalog.new(account_id, user.email, McpTools::TOOLS.list_tools_for_user(user))
    respond_with { json catalog.to_json }
  end

  # Distinguishes absent tools (404), denied access (403) and invalid input (422).
  def execute : String
    user = current_user
    access = McpTools::TOOLS.resolve(params[:name], user)
    if access.outcome.not_found?
      return respond_with(404) { json McpTools::Refusal.new("Tool not found").to_json }
    end
    unless tool = access.tool
      return respond_with(403) { json McpTools::Refusal.new("You don't have permission to execute this tool").to_json }
    end

    input = McpTools::ToolRequest.from_json(request.read_document_body)
    result = tool.execute(input, user)
    Log.info { "Executed MCP tool #{tool.metadata.name}" }
    respond_with { json result }
  rescue JSON::ParseException
    respond_with(422) { json McpTools::Refusal.new("Invalid tool request").to_json }
  end

  # Returns the placeholder MCP tool execution history for the signed-in user.
  def history : String
    respond_with { json History.new(account_id).to_json }
  end

  # Returns the placeholder MCP tool configuration map for the signed-in user.
  def configurations : String
    respond_with { json Configurations.new(account_id).to_json }
  end

  private def account_id : Int64
    current_user.id || raise Amber::Exceptions::Forbidden.new("User authentication required")
  end
end
