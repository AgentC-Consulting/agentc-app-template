require "crypto/bcrypt/password"
require "grant"

module Users
  class Admin < Grant::Base
    connection pg
    table admin_users

    column id : Int64, primary: true
    column email : String = ""
    column password_digest : String = ""
    column api_key : String?
    column api_secret : String?
    column last_login_at : Time?
    timestamps

    # Virtual attributes for password handling
    property password : String?
    property password_confirmation : String?

    validates_presence_of :email, message: "is required"
    validates_uniqueness_of :email, message: "must be unique"

    # Callbacks
    before_save :hash_password
    before_save :generate_api_credentials_if_needed

    # Authentication methods
    def authenticate(password : String) : Admin?
      return if password_digest.empty?

      if Crypto::Bcrypt::Password.new(password_digest).verify(password)
        self
      end
    end

    # API key authentication
    def self.authenticate_by_api_key(api_key : String, api_secret : String) : Admin?
      admin = find_by(api_key: api_key)
      return unless admin
      return unless admin.api_secret == api_secret
      admin
    end

    private def hash_password
      if password = @password
        self.password_digest = Crypto::Bcrypt::Password.create(password).to_s
      end
    end

    private def generate_api_credentials_if_needed
      if new_record? && api_key.nil?
        self.api_key = Random::Secure.urlsafe_base64(32)
        self.api_secret = Random::Secure.urlsafe_base64(32)
      end
    end

    # Class methods for authentication
    def self.find_by_email(email : String) : Admin?
      find_by(email: email)
    end

    def self.authenticate(email : String, password : String) : Admin?
      admin = find_by_email(email)
      return unless admin
      admin.authenticate(password)
    end
  end
end
