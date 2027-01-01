# AgentC App Template

Start an [Amber V2](https://amberframework.org) app with a working sign-in form, a protected dashboard, two Grant user models, PostgreSQL migrations, and request specs. This is the MIT-licensed core of AgentC's premium template.

## Quick start

Use Bash on macOS or Linux with Git, Crystal Alpha 1.22.3-incremental-12, Minecart 2025.11.25.14, PostgreSQL 17, OpenSSL, curl, and shasum. The PostgreSQL server must accept TCP connections on 127.0.0.1 and allow your local role to create databases. On macOS, the [Amber installation guide](https://github.com/amberframework/amber/blob/v2.0.0-rc.1/docs/release-candidate-1/install.md) covers both Homebrew taps and the formula trust step. Homebrew installs Minecart 2025.11.25.15, which also accepts this lock. The starter needs no Amber CLI, so you can start without the CLI version that the guide waits for. If you use Homebrew PostgreSQL, add its bin directory to PATH and start the service first.

From an empty directory, clone the template or substitute the URL of your own copy.

```bash
git clone https://github.com/AgentC-Consulting/agentc-app-template.git .
bin/setup
bin/server
```

Open [the sign-in page](http://127.0.0.1:3000/login). Use **user@example.com** and the generated **DEMO_PASSWORD** in your local `.env`. The same development password works for **admin@example.com**. Follow **Profile** to check your account type, then sign out. Stop the server with Ctrl+C.

Setup creates a private `.env`, installs the frozen shards, checks the browser module hashes, builds the migration runner and applies both migrations to the development and test databases. Rerunning it preserves existing accounts and passwords. Keep the generated password local. The sample accounts belong only in development.

### Custom database settings

Setup defaults to the current shell user and port 5432. For a different local PostgreSQL server, set `DB_HOST`, `DB_PORT`, `DB_USER` and `DB_PASSWORD` in your shell or in `.env`, then run `bin/setup` again. If you created `.env` yourself, give `DEMO_PASSWORD` a random value of at least six characters. Use shell quoting for values with spaces or special characters.

The defaults are `agentc_app_template_oss_development` and `agentc_app_template_oss_test`. Only development honors `DB_NAME`. Specs truncate the two user tables in the dedicated test database. Setup refuses a database URL so it can provision both databases on the same server. The app and migration runner accept `DATABASE_URL` outside test.

### Run the checks

From the project root, use a Bash shell. The first three lines load overrides for the standalone commands.

```bash
set -a
source .env
set +a
bin/migrate status
crystal-alpha tool format --check src config db spec
crystal-alpha spec -Dwithout_mt --error-on-warnings
```

Use `bin/migrate up` for new SQL migrations and `APP_ENV=test bin/migrate up` for the test database. To rename the project, run `bin/new-app my_app` before setup. This changes the default database names and leaves existing databases in place.

## Examples to copy

| Start with | Follow the behavior |
| --- | --- |
| [Regular user](src/models/users/regular.cr) | [Model specs](spec/models/users/regular_spec.cr) cover storage, uniqueness, and BCrypt authentication. |
| [Sign-in controller](src/controllers/public/session_controller.cr) | [Request specs](spec/controllers/authentication_spec.cr) use the rendered CSRF token and session cookie. |
| [Home page](src/views/components/pages/home_page_component.cr) | [Component specs](spec/components/pages/home_page_component_spec.cr) exercise both navigation states. |
| [Routes](config/routes.cr) | [Authenticated requests](spec/controllers/authenticated_routes_spec.cr) follow a visitor from login through logout. |
| [User mailer](src/mailers/user_mailer.cr) | [Delivery specs](spec/mailers/user_mailer_spec.cr) inspect messages with Amber's memory adapter. |

## What's included

- Amber 2.0.0-rc.1 provides routing, sessions, CSRF and mail. Development and test keep sessions and mail in memory. A restart signs users out.
- Grant 0.32.6 supplies the PostgreSQL driver. [Micrate](db/micrate.cr) applies the SQL files in `db/migrations`.
- asset_pipeline 0.45.0 renders components and fingerprints the login controller. Setup verifies Stimulus and Turbo before serving them locally. The page verifies the Tailwind browser script with subresource integrity.
- Gemma uses local storage in development and test. Configure the S3 settings in [.env.example](.env.example) for production.
- The [MCP registry](src/mcp_tools/registry.cr) includes a read-only user profile example. Profile edits need editable fields and a save operation. History and configuration are placeholders that need persistence.
- Sign-up, remember-me and password recovery are interface examples. To enable them, add routes, token handling, and delivery settings. The email templates use example links. The [upload controller example](src/controllers/users_controller.cr.example) requires an application-specific model, views, and routes.

## Dependency and deployment notes

[shard.yml](shard.yml) pins the tag commits used by the application. [shard.lock](shard.lock) verifies the complete dependency graph. Two dependencies require source pins. Gemma 0.7.0 has no upstream tag. The Micrate 0.15.1 tag requires crystal-db 0.11, so the template uses its db 0.15-compatible commit. The generated lock also pins the transitive tags Beryl 0.2.14, Mica 0.10.6 and crystal-db 0.15.0 by version and checksum. A [spec](spec/config/readme_versions_spec.cr) compares the library versions named here with the lock.

The [Linux CI workflow](.github/workflows/ci.yml) builds the [Dockerfile](Dockerfile) target `ci` on x86-64. The final image includes `migrate.sh` and the release executable. Configure `DATABASE_URL`, `AMBER_SERVER_SECRET_KEY_BASE`, the S3 settings, and your Amber mailer adapter before deployment. Run migrations before starting the app. Use a shared session adapter when running multiple processes.

## License

MIT © AgentC Consulting. See [LICENSE](LICENSE).
