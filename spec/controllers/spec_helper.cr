require "../spec_helper"
require "../request_helper"
require "../support/admin_example_tool"

McpTools::TOOLS.register(AdminExampleTool.new)

# One cookie jar per example. The token comes from the same page a browser sees.
class SessionVisitor
  include RequestHelper

  # Requests sent and sign-ins tried by all visitors of this process.
  class_getter requests = 0_u32
  class_getter sign_ins = 0_u32

  @cookies = HTTP::Cookies.new

  def handler : Amber::Pipe::Pipeline
    Amber::Server.handler
  end

  def visit(path : String, accept : String = "text/html") : HTTP::Client::Response
    remember(get(path, headers_for(accept)))
  end

  def sign_in(body : String, accept : String = "text/html") : HTTP::Client::Response
    @@sign_ins += 1_u32
    token = URI.encode_www_form(form_token)
    remember(post("/login", headers_for(accept), "#{body}&_csrf=#{token}"))
  end

  def execute(tool : String, body : String = %({"action":"get"}), content_type : String = "application/json") : HTTP::Client::Response
    token = form_token
    headers = headers_for("application/json")
    headers["X-CSRF-Token"] = token
    headers["Content-Type"] = content_type
    remember(post("/mcp/tools/#{tool}/execute", headers, body))
  end

  # Reads the session carried by this visitor through Amber's configured store.
  def session_store : Amber::Router::Session::AbstractStore
    request = HTTP::Request.new("GET", "/profile", headers_for("text/html"))
    response = HTTP::Server::Response.new(IO::Memory.new)
    HTTP::Server::Context.new(request, response).session
  end

  private def form_token : String
    page = visit("/login")
    match = page.body.match(/name="_csrf" value="([^"]+)"/) || raise "Missing login form token (HTTP #{page.status_code})"
    match[1]
  end

  private def headers_for(accept : String) : HTTP::Headers
    @cookies.add_request_headers(HTTP::Headers{"Accept" => accept, "Host" => "localhost"})
  end

  private def remember(response : HTTP::Client::Response) : HTTP::Client::Response
    @@requests += 1_u32
    @cookies.fill_from_server_headers(response.headers)
    response
  end
end
