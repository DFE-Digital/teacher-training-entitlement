# The test environment is used exclusively to run your application's
# test suite. You never need to work with it otherwise. Remember that
# your test database is "scratch space" for the test suite and is wiped
# and recreated between test runs. Don't rely on the data there!

Rails.application.configure do
  # Settings specified here will take precedence over those in config/application.rb.

  # While tests run files are not watched, reloading is not necessary.
  config.enable_reloading = false

  # Eager loading loads your entire application. When running a single test locally,
  # this is usually not necessary, and can slow down your test suite. However, it's
  # recommended that you enable it in continuous integration systems to ensure eager
  # loading is working properly before deploying your code.
  config.eager_load = ENV["CI"].present?

  # Configure public file server for tests with cache-control for performance.
  config.public_file_server.headers = { "cache-control" => "public, max-age=3600" }

  # Show full error reports.
  config.consider_all_requests_local = true
  config.cache_store = :null_store

  # Render exception templates for rescuable exceptions and raise for other exceptions.
  config.action_dispatch.show_exceptions = :rescuable

  # Skip SQL logging: every query is otherwise written to log/test.log.
  config.active_record.logger = nil

  # Keep debug logs out of log/test.log, which grows to gigabytes.
  config.log_level = :info

  # Disable request forgery protection in test environment.
  config.action_controller.allow_forgery_protection = false

  # Store uploaded files on the local file system in a temporary directory.
  config.active_storage.service = :test

  # Tell Action Mailer not to deliver emails to the real world.
  # The :test delivery method accumulates sent emails in the
  # ActionMailer::Base.deliveries array.
  config.action_mailer.delivery_method = :test

  # Set host to be used by links generated in mailer templates.
  config.action_mailer.default_url_options = { host: "example.com" }

  # Print deprecation notices to the stderr.
  config.active_support.deprecation = :stderr

  # Raises error for missing translations.
  config.i18n.raise_on_missing_translations = true

  # Annotate rendered view with file names.
  # config.action_view.annotate_rendered_view_with_filenames = true

  # Raise error when a before_action's only/except options reference missing actions.
  config.action_controller.raise_on_missing_callback_actions = true

  config.middleware.use RackSessionAccess::Middleware

  # ActiveRecord encryption keys for testing
  config.active_record.encryption.primary_key = "test-primary-key-32-bytes-long!"
  config.active_record.encryption.deterministic_key = "test-deterministic-key-32-bytes!"
  config.active_record.encryption.key_derivation_salt = "test-key-derivation-salt-value!"

  # Teacher Auth / TRS config for testing
  config.x.teacher_auth.domain = "https://teacher-auth.example.com"
  config.x.teacher_auth.client_id = "teacher-training-entitlement"
  config.x.teacher_auth.client_secret = "test-secret"
  config.x.teacher_auth.one_login_home_url = "https://home.integration.account.gov.uk"
  config.x.trs_api_url = "https://trs-api.example.com"

  config.service_base_url = "http://test.tte.education.gov.uk"
  config.sign_in_link = "http://test.local"
  config.feedback_link = "http://test.feedback.education.gov.uk"
end
