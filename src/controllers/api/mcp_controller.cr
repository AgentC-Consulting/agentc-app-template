require "mcprotocol"

module ApiControllers
  # Exposes public MCP discovery endpoints.
  class McpController < ApplicationController
    # Serializable feature flag indicating whether an MCP capability is supported.
    record Capability, supports : Bool do
      include JSON::Serializable
    end

    private struct Capabilities
      def initialize
      end

      include JSON::Serializable
      getter tools = Capability.new(true)
      getter resources = Capability.new(false)
      getter prompts = Capability.new(false)
    end

    private struct Implementation
      def initialize
      end

      include JSON::Serializable
      getter name = "agentc_app_template"
      getter version = "0.1.0"
    end

    private struct Handshake
      def initialize
      end

      include JSON::Serializable
      getter protocol_version = "1.0.0"
      getter implementation = Implementation.new
      getter capabilities = Capabilities.new
    end

    # Returns the MCP protocol version, implementation info, and supported capabilities as JSON.
    def handshake : String
      respond_with { json Handshake.new.to_json }
    end
  end
end
