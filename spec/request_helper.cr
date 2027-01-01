require "http"

# What the specs have sent: all requests, and the tries to sign in among them.
record SentRequests, requests : UInt32 = 0_u32, sign_ins : UInt32 = 0_u32 do
  def +(other : SentRequests) : SentRequests
    SentRequests.new(requests + other.requests, sign_ins + other.sign_ins)
  end

  def -(other : SentRequests) : SentRequests
    SentRequests.new(requests - other.requests, sign_ins - other.sign_ins)
  end
end

module RequestHelper
  class_getter sent = SentRequests.new

  # Called at the one place that hands a request to the app. It reads nothing
  # from the request, so the app refuses what it refuses without the specs.
  def self.count_request : Nil
    @@sent += SentRequests.new(requests: 1_u32)
  end

  # Called by CountSignIns, which knows the route that the app chose.
  def self.count_sign_in : Nil
    @@sent += SentRequests.new(sign_ins: 1_u32)
  end

  macro included
    {% http_read_verbs = %w(get head options trace connect) %}
    {% http_write_verbs = %w(post put patch delete) %}
    {% http_verbs = http_read_verbs + http_write_verbs %}

    {% for method in http_verbs %}
      def {{method.id}}(path : String, headers : HTTP::Headers? = nil, body : String? = nil) : HTTP::Client::Response
        request = HTTP::Request.new("{{method.id}}".upcase, path, headers, body )
        {% if http_write_verbs.includes? method %}
          request.headers["Content-Type"] ||= "application/x-www-form-urlencoded"
        {% end %}
        process_request(request)
      end
    {% end %}
  end

  private def process_request(request : HTTP::Request) : HTTP::Client::Response
    RequestHelper.count_request
    io = IO::Memory.new
    response = HTTP::Server::Response.new(io)
    context = HTTP::Server::Context.new(request, response)
    handler.call(context)
    response.close
    io.rewind
    client_response = HTTP::Client::Response.from_io(io, decompress: false)
    client_response
  end
end
