module McpTools
  # Read-only MCP tool returning profile details for the authenticated account.
  class UserProfileTool < BaseTool
    # Serializable profile summary returned by `UserProfileTool#execute`.
    record Profile, id : Int64, email : String, user_type : String, created_at : Time? do
      include JSON::Serializable
    end

    # Serializable success envelope wrapping a `Profile`.
    record Result, profile : Profile do
      include JSON::Serializable

      # Always `true` for successful profile responses.
      getter success : Bool = true
    end

    # Returns metadata advertising the `user_profile` tool and its required `action` field.
    def metadata : Metadata
      Metadata.new("user_profile", "View your profile with action get", MCProtocol::ToolInputSchema.new(required: ["action"]))
    end

    # Returns the signed-in user's profile for `"get"`, or a refusal JSON payload otherwise.
    #
    # Regular and admin ids are independent sequences. The pipe already loaded
    # the exact account, so a second lookup by numeric id could switch users.
    def execute(input : ToolRequest, user : CurrentUser) : String
      case AccessRules.classify_tool_action(input.action)
      when AccessRules::ToolAction::Get
        id = user.id || raise Amber::Exceptions::Forbidden.new("User authentication required")
        Result.new(Profile.new(id, user.email, user.class.name, user.created_at)).to_json
      when AccessRules::ToolAction::Update
        Refusal.new("Profile updates require editable profile fields").to_json
      else
        Refusal.new("Expected action get").to_json
      end
    end
  end
end
