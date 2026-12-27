require "../config/database"
require "../src/domain/access_rules"
require "../src/models/users/**"

raise "Seeds require development" unless APP_ENV == "development"
password = ENV["DEMO_PASSWORD"]? || raise "Set DEMO_PASSWORD in .env"
raise "Use at least six characters for DEMO_PASSWORD" unless AccessRules.password_long_enough?(password)

unless Users::Regular.find_by(email: "user@example.com")
  user = Users::Regular.new
  user.email = "user@example.com"
  user.password = password
  user.save!
end

unless Users::Admin.find_by(email: "admin@example.com")
  admin = Users::Admin.new
  admin.email = "admin@example.com"
  admin.password = password
  admin.save!
end
