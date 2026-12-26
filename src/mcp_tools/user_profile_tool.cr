module McpTools
  class UserProfileTool < BaseTool
    record Profile, id : Int64, email : String, user_type : String, created_at : Time? do
      include JSON::Serializable
    end

    record Result, profile : Profile do
      include JSON::Serializable
      getter success : Bool = true
    end

    def metadata : Metadata
      Metadata.new("user_profile", "View your profile with action get", MCProtocol::ToolInputSchema.new(required: ["action"]))
    end

    # Regular and admin ids are independent sequences. The pipe already loaded
    # the exact account, so a second lookup by numeric id could switch users.
    def execute(input : ToolRequest, user : CurrentUser) : String
      if input.action == "get"
        id = user.id || raise Amber::Exceptions::Forbidden.new("User authentication required")
        Result.new(Profile.new(id, user.email, user.class.name, user.created_at)).to_json
      elsif input.action == "update"
        Refusal.new("Profile updates require editable profile fields").to_json
      else
        Refusal.new("Expected action get").to_json
      end
    end
  end
end
