require "faker"
require "csv"

return unless Rails.env.in?(%w[development review sandbox])

PaperTrail.enabled = false

Faker::Config.locale = "en-GB"

def load_base_file(file)
  base_file = Rails.root.join("db", "seeds", "base", file)

  load(base_file)
end

def with_versioning
  was_enabled = PaperTrail.enabled?
  was_enabled_for_request = PaperTrail.request.enabled?
  PaperTrail.enabled = true
  PaperTrail.request.enabled = true
  begin
    yield
  ensure
    PaperTrail.enabled = was_enabled
    PaperTrail.request.enabled = was_enabled_for_request
  end
end

def monotonic_now
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

def format_duration(seconds)
  seconds < 60 ? sprintf("%.1fs", seconds) : sprintf("%dm %02ds", seconds / 60, seconds % 60)
end

def report_progress(label)
  started_at = monotonic_now
  $stdout.print("  #{label.ljust(32, '.')} ")
  $stdout.flush
  yield
  $stdout.puts("done (#{format_duration(monotonic_now - started_at)})")
rescue StandardError
  $stdout.puts("FAILED after #{format_duration(monotonic_now - started_at)}")
  raise
end

Rails.logger.info("Seeding database")
$stdout.puts("Seeding #{Rails.env} database")
seeding_started_at = monotonic_now

# Due to migrations modifying the tables, we need to reset column informations before running seeds
ApplicationRecord.descendants.each(&:reset_column_information)

# Ensure course/course group are first so the replant for
# review apps doesn't cause the container to go into an
# unhealthy state for too long (as courses are loaded in healthcheck).
[
  "add_courses.rb",
  "add_feature_flags.rb",
  "add_childcare_providers.rb",
  "add_schools.rb",
  "add_lead_providers.rb",
  "add_teachers.rb",
  "add_email_update_subscriptions.rb",
  "add_lead_provider_courses.rb",
  "add_test_data.rb",
  "add_api_tokens.rb",
  "process_statements.rb",
].each do |seed_file|
  Rails.logger.info("seeding #{seed_file}")
  report_progress(File.basename(seed_file, ".rb").humanize) do
    ApplicationRecord.transaction do
      load_base_file(seed_file)
    rescue StandardError => e
      Rails.logger.error("Seed error #{seed_file}: #{e.message}")
      raise
    end
  end
end

$stdout.puts("Seeded in #{format_duration(monotonic_now - seeding_started_at)}")
