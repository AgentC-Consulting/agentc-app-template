require "uri"

# Builds PostgreSQL connection addresses from an environment name and typed settings.
#
# Specs truncate both user tables, so test runs always target the dedicated
# test database even when the parent shell exports a development URL.
module DatabaseUrl
  # Dedicated database name used whenever the environment is `"test"`.
  TEST_DATABASE = "agentc_app_template_oss_test"

  # Default database name used outside the test environment when `DB_NAME` is unset.
  DEFAULT_DATABASE = "agentc_app_template_oss_development"

  # Default PostgreSQL host used when `DB_HOST` is unset or empty.
  DEFAULT_HOST = "127.0.0.1"

  # Default PostgreSQL port used when `DB_PORT` is unset or empty.
  DEFAULT_PORT = "5432"

  # Immutable database settings passed into `DatabaseUrl.for_environment`.
  #
  # Empty strings are normalized to `nil` so an empty setting counts as not set.
  struct Settings
    # Explicit `DATABASE_URL` override, or `nil` when unset or empty.
    getter database_url : String?

    # Explicit `DATABASE_URI` override, or `nil` when unset or empty.
    getter database_uri : String?

    # Explicit `DB_NAME` override outside tests, or `nil` when unset or empty.
    getter db_name : String?

    # Explicit `DB_HOST` override, or `nil` when unset or empty.
    getter db_host : String?

    # Explicit `DB_PORT` override, or `nil` when unset or empty.
    getter db_port : String?

    # Explicit `DB_USER` override, or `nil` when unset or empty.
    getter db_user : String?

    # Explicit `DB_PASSWORD` override, or `nil` when unset or empty.
    getter db_password : String?

    # Fallback user name used when `db_user` is unset or empty.
    getter default_user : String

    # Builds normalized settings from optional raw strings.
    def initialize(
      database_url : String? = nil,
      database_uri : String? = nil,
      db_name : String? = nil,
      db_host : String? = nil,
      db_port : String? = nil,
      db_user : String? = nil,
      db_password : String? = nil,
      @default_user : String = "",
    )
      @database_url = present_or_nil(database_url)
      @database_uri = present_or_nil(database_uri)
      @db_name = present_or_nil(db_name)
      @db_host = present_or_nil(db_host)
      @db_port = present_or_nil(db_port)
      @db_user = present_or_nil(db_user)
      @db_password = present_or_nil(db_password)
    end

    # Reads all database environment variables once at the process boundary.
    def self.from_env(default_user : String = `whoami`.strip) : self
      new(
        database_url: ENV["DATABASE_URL"]?,
        database_uri: ENV["DATABASE_URI"]?,
        db_name: ENV["DB_NAME"]?,
        db_host: ENV["DB_HOST"]?,
        db_port: ENV["DB_PORT"]?,
        db_user: ENV["DB_USER"]?,
        db_password: ENV["DB_PASSWORD"]?,
        default_user: default_user
      )
    end

    # Returns the owner-supplied explicit URL (`DATABASE_URL` before `DATABASE_URI`), if any.
    def owner_url : String?
      @database_url || @database_uri
    end

    # Returns the effective user name after applying `default_user`.
    def effective_user : String
      @db_user || @default_user
    end

    # Returns the effective host after applying `DEFAULT_HOST`.
    def effective_host : String
      @db_host || DEFAULT_HOST
    end

    # Returns the effective port after applying `DEFAULT_PORT`.
    def effective_port : String
      @db_port || DEFAULT_PORT
    end

    private def present_or_nil(value : String?) : String?
      return nil if value.nil? || value.empty?
      value
    end
  end

  # A plain-word contract checked against `DatabaseUrl.for_environment`.
  struct Rule
    # Plain-word statement of what must hold.
    getter statement : String

    # Predicate that returns `true` when *address* satisfies the rule for *environment* and *settings*.
    getter check : Proc(String, Settings, String, Bool)

    # Creates a named rule backed by *check*.
    def initialize(@statement : String, &@check : String, Settings, String -> Bool)
    end

    # Evaluates the rule for *environment*, *settings*, and the computed *address*.
    def satisfied?(environment : String, settings : Settings, address : String) : Bool
      @check.call(environment, settings, address)
    end
  end

  # Plain-word rules shared by the implementation and its exhaustive proof walk.
  RULES = [
    Rule.new("a test run always uses the test database") do |environment, _settings, address|
      if environment == "test"
        uri = URI.parse(address)
        uri.scheme == "postgres" && uri.path == "/#{TEST_DATABASE}"
      else
        true
      end
    end,
    Rule.new("an address given by the owner wins outside tests") do |environment, settings, address|
      if environment != "test" && (owner_url = settings.owner_url)
        address == owner_url
      else
        true
      end
    end,
    Rule.new("outside tests without an owner URL, DB_NAME overrides the default database") do |environment, settings, address|
      if environment != "test" && settings.owner_url.nil?
        expected_db = settings.db_name || DEFAULT_DATABASE
        URI.parse(address).path == "/#{expected_db}"
      else
        true
      end
    end,
    Rule.new("host and port default when unset or empty") do |environment, settings, address|
      if environment == "test" || settings.owner_url.nil?
        uri = URI.parse(address)
        uri.host == settings.effective_host && uri.port.to_s == settings.effective_port
      else
        true
      end
    end,
    Rule.new("user name and password arrive unchanged after decoding") do |environment, settings, address|
      if environment == "test" || settings.owner_url.nil?
        uri = URI.parse(address)
        expected_user = settings.effective_user
        expected_password = settings.db_password
        uri.user == expected_user && uri.password == expected_password
      else
        true
      end
    end,
  ]

  # Resolves the PostgreSQL connection URL for *environment* and *settings*.
  #
  # When *environment* is `"test"`, owner URLs and `DB_NAME` are ignored so
  # test runs always isolate to `TEST_DATABASE`. Outside `"test"`,
  # `DATABASE_URL` takes precedence over `DATABASE_URI`, which takes precedence
  # over component `DB_*` settings.
  def self.for_environment(environment : String, settings : Settings = Settings.from_env) : String
    if environment == "test"
      database = TEST_DATABASE
    else
      if url = settings.owner_url
        return url
      end
      database = settings.db_name || DEFAULT_DATABASE
    end

    encoded_user = URI.encode_www_form(settings.effective_user, space_to_plus: false)
    password = settings.db_password
    credentials = if password
                    "#{encoded_user}:#{URI.encode_www_form(password, space_to_plus: false)}"
                  else
                    encoded_user
                  end
    "postgres://#{credentials}@#{settings.effective_host}:#{settings.effective_port}/#{database}"
  end
end
