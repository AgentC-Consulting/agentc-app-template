# MCP Tools Quick Start Guide

## Start with the profile tool

1. Open [UserProfileTool](../../src/mcp_tools/user_profile_tool.cr). Its metadata names the tool `user_profile`. Its `permission` method admits signed-in users.
2. Check [the initializer](../../config/initializers/mcp_tools.cr). It registers one instance at boot.

   ```crystal
   McpTools::TOOLS.register(McpTools::UserProfileTool.new)
   ```

3. In an authenticated controller, use `McpTools::TOOLS.list_tools_for_user(current_user)` for discovery and `McpTools::TOOLS.resolve("user_profile", current_user)` for access. A successful lookup exposes the tool in `access.tool` when assigned to `access`.
4. Follow the [permission specs](../../spec/controllers/permissions_spec.cr) to sign in, obtain a CSRF token and request the profile with `{"action":"get"}`.

For another tool, implement the same typed interface and register its instance alongside the profile tool. The patterns below sketch other domains. Adapt their inputs and outputs to the template's typed interface.

## Common Tool Patterns

### 1. Database Query Tool

```crystal
class UserSearchTool < MCProtocol::Tool
  def self.metadata
    {
      name: "user_search",
      description: "Search for users by criteria",
      parameters: {
        type: "object",
        properties: {
          query: {type: "string"},
          limit: {type: "integer", default: 10}
        },
        required: ["query"]
      }
    }
  end

  def execute(params : JSON::Any) : JSON::Any
    query = params["query"].as_s
    limit = params["limit"]?.try(&.as_i) || 10
    
    users = User.where { _name.ilike("%#{query}%") }.limit(limit).to_a
    
    JSON.parse({
      success: true,
      count: users.size,
      users: users.map(&.to_h)
    }.to_json)
  end
end
```

### 2. External API Tool

```crystal
class WeatherTool < MCProtocol::Tool
  def self.metadata
    {
      name: "weather",
      description: "Get weather for a location",
      parameters: {
        type: "object",
        properties: {
          city: {type: "string"},
          units: {
            type: "string",
            enum: ["metric", "imperial"],
            default: "metric"
          }
        },
        required: ["city"]
      }
    }
  end

  def execute(params : JSON::Any) : JSON::Any
    city = params["city"].as_s
    units = params["units"]?.try(&.as_s) || "metric"
    
    # Make API call (example)
    response = HTTP::Client.get(
      "https://api.weather.com/v1/weather?city=#{city}&units=#{units}",
      headers: HTTP::Headers{"API-Key" => ENV["WEATHER_API_KEY"]}
    )
    
    JSON.parse({
      success: true,
      weather: JSON.parse(response.body)
    }.to_json)
  end
end
```

### 3. File Processing Tool

```crystal
class CsvProcessorTool < MCProtocol::Tool
  def self.metadata
    {
      name: "csv_processor",
      description: "Process CSV files",
      parameters: {
        type: "object",
        properties: {
          file_path: {type: "string"},
          operation: {
            type: "string",
            enum: ["count", "preview", "stats"]
          }
        },
        required: ["file_path", "operation"]
      }
    }
  end

  def execute(params : JSON::Any) : JSON::Any
    file_path = params["file_path"].as_s
    operation = params["operation"].as_s
    
    unless File.exists?(file_path)
      return JSON.parse({success: false, error: "File not found"}.to_json)
    end
    
    result = case operation
    when "count"
      {rows: File.read_lines(file_path).size}
    when "preview"
      {preview: File.read_lines(file_path).first(5)}
    when "stats"
      lines = File.read_lines(file_path)
      {
        rows: lines.size,
        columns: lines.first?.try(&.split(",").size) || 0
      }
    else
      {error: "Unknown operation"}
    end
    
    JSON.parse({success: true, data: result}.to_json)
  end
end
```

## Quick Tips

1. **Always validate parameters** - Check for required fields and types
2. **Handle errors gracefully** - Return structured error responses
3. **Keep tools focused** - Each tool should do one thing well
4. **Document parameters clearly** - Use descriptive names and descriptions
5. **Test thoroughly** - Write specs for edge cases
6. **Use type safety** - Leverage Crystal's type system
7. **Consider performance** - Cache expensive operations
8. **Log important events** - Track usage and errors

## Debugging Tools

### Enable Debug Logging

```crystal
class DebugTool < MCProtocol::Tool
  def execute(params : JSON::Any) : JSON::Any
    Log.debug { "Received params: #{params.to_pretty_json}" }
    
    result = perform_operation(params)
    
    Log.debug { "Returning result: #{result.to_pretty_json}" }
    result
  end
end
```

### Test in Crystal Playground

```crystal
# Quick test script
require "./src/mcp_tools/hello_world_tool"

tool = McpTools::HelloWorldTool.new
params = JSON.parse(%({"name": "Test"}))
result = tool.execute(params)
puts result.to_pretty_json
```

## Next Steps

1. Read the [full documentation](README.md) for advanced features
2. Explore example tools in `src/mcp_tools/examples/`
3. Check the [MCP Protocol specification](https://mcprotocol.ai)
4. Join the community discussions