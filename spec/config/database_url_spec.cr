require "spec"
require "../../config/database_url"

private def with_database_env(values : Hash(String, String?), &)
  keys = ["DATABASE_URL", "DATABASE_URI", "DB_NAME", "DB_HOST", "DB_PORT", "DB_USER", "DB_PASSWORD"]
  saved = {} of String => String?
  keys.each do |key|
    saved[key] = ENV[key]?
  end
  begin
    keys.each do |key|
      if values.has_key?(key)
        if val = values[key]
          ENV[key] = val
        else
          ENV.delete(key)
        end
      else
        ENV.delete(key)
      end
    end
    yield
  ensure
    saved.each do |key, original|
      if original
        ENV[key] = original
      else
        ENV.delete(key)
      end
    end
  end
end

describe DatabaseUrl do
  describe ".for_environment" do
    it "proves all plain-word rules across every combination of environment and settings" do
      environments = ["test", "development", "production"]
      url_values = [nil, "", "postgres://owner_url:secret@db.internal:5433/custom_url"]
      uri_values = [nil, "", "postgres://owner_uri:secret@db.internal:5434/custom_uri"]
      name_values = [nil, "", "custom_dev_db"]
      host_values = [nil, "", "db.example.internal"]
      port_values = [nil, "", "5439"]
      user_values = [nil, "", "dev user+1@x"]
      password_values = [nil, "", "p@ss:w/rd#1 %20+"]
      default_user = "shell user+0"

      cases = 0_u32
      started_at = Time.instant

      environments.each do |env|
        url_values.each do |database_url|
          uri_values.each do |database_uri|
            name_values.each do |db_name|
              host_values.each do |db_host|
                port_values.each do |db_port|
                  user_values.each do |db_user|
                    password_values.each do |db_password|
                      settings = DatabaseUrl::Settings.new(
                        database_url: database_url,
                        database_uri: database_uri,
                        db_name: db_name,
                        db_host: db_host,
                        db_port: db_port,
                        db_user: db_user,
                        db_password: db_password,
                        default_user: default_user
                      )
                      address = DatabaseUrl.for_environment(env, settings)
                      cases += 1_u32

                      DatabaseUrl::RULES.each do |rule|
                        unless rule.satisfied?(env, settings, address)
                          fail "Rule failed: \"#{rule.statement}\" for env=#{env.inspect}, settings=#{settings.inspect}, address=#{address.inspect}"
                        end
                      end

                      # Rule: an empty setting counts as not set.
                      nil_equivalent = DatabaseUrl::Settings.new(
                        database_url: database_url == "" ? nil : database_url,
                        database_uri: database_uri == "" ? nil : database_uri,
                        db_name: db_name == "" ? nil : db_name,
                        db_host: db_host == "" ? nil : db_host,
                        db_port: db_port == "" ? nil : db_port,
                        db_user: db_user == "" ? nil : db_user,
                        db_password: db_password == "" ? nil : db_password,
                        default_user: default_user
                      )
                      expected_when_unset = DatabaseUrl.for_environment(env, nil_equivalent)
                      if address != expected_when_unset
                        fail "Rule failed: \"an empty setting counts as not set\" for env=#{env.inspect}, address=#{address.inspect}, expected=#{expected_when_unset.inspect}"
                      end
                    end
                  end
                end
              end
            end
          end
        end
      end

      elapsed = (Time.instant - started_at).total_seconds
      cases.should eq(6561_u32)
      STDERR.printf("  [proof:DatabaseUrl] %d cases in %.4fs\n", cases, elapsed)
    end

    context "at the boundary" do
      it "prefers DATABASE_URL over DATABASE_URI outside test and omits colon when password is empty" do
        settings = DatabaseUrl::Settings.new(
          database_url: "postgres://primary@127.0.0.1:5432/app",
          database_uri: "postgres://secondary@127.0.0.1:5432/app",
          default_user: "postgres"
        )
        DatabaseUrl.for_environment("development", settings).should eq("postgres://primary@127.0.0.1:5432/app")

        no_password = DatabaseUrl::Settings.new(db_user: "postgres", db_password: "", default_user: "fallback")
        url = DatabaseUrl.for_environment("test", no_password)
        url.should eq("postgres://postgres@#{DatabaseUrl::DEFAULT_HOST}:#{DatabaseUrl::DEFAULT_PORT}/#{DatabaseUrl::TEST_DATABASE}")
      end
    end

    context "just past the boundary" do
      it "ignores owner URLs and DB_NAME in test and treats empty settings as unset" do
        settings = DatabaseUrl::Settings.new(
          database_url: "postgres://prod:secret@prod.internal:5432/prod_db",
          database_uri: "postgres://prod2:secret@prod.internal:5432/prod_db",
          db_name: "prod_db",
          db_host: "",
          db_port: "",
          db_user: "",
          db_password: "",
          default_user: "localuser"
        )
        url = DatabaseUrl.for_environment("test", settings)
        url.should eq("postgres://localuser@#{DatabaseUrl::DEFAULT_HOST}:#{DatabaseUrl::DEFAULT_PORT}/#{DatabaseUrl::TEST_DATABASE}")
        url.should_not contain("prod_db")
      end
    end
  end

  describe "Settings.from_env" do
    it "reads ENV once at the edge and normalizes empty strings to nil" do
      with_database_env({
        "DATABASE_URL" => "",
        "DATABASE_URI" => "postgres://uri-owner@db.local:5432/app",
        "DB_HOST"      => "",
        "DB_PORT"      => "5433",
        "DB_USER"      => "edge user",
        "DB_PASSWORD"  => "agentc-placeholder:db@pass#1",
      }) do
        settings = DatabaseUrl::Settings.from_env(default_user: "ignored")
        settings.database_url.should be_nil
        settings.database_uri.should eq("postgres://uri-owner@db.local:5432/app")
        settings.db_host.should be_nil
        settings.db_port.should eq("5433")
        settings.db_user.should eq("edge user")
        settings.db_password.should eq("agentc-placeholder:db@pass#1")

        DatabaseUrl.for_environment("development", settings).should eq("postgres://uri-owner@db.local:5432/app")
        test_uri = URI.parse(DatabaseUrl.for_environment("test", settings))
        test_uri.host.should eq(DatabaseUrl::DEFAULT_HOST)
        test_uri.port.should eq(5433)
        test_uri.user.should eq("edge user")
        test_uri.password.should eq("agentc-placeholder:db@pass#1")
        test_uri.path.should eq("/#{DatabaseUrl::TEST_DATABASE}")
      end
    end
  end
end
