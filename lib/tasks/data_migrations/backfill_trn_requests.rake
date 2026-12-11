require "data_migrations/backfill_trn_requests"

namespace :data_migrations do
  desc "Backfill trn_requests for TRN-less teachers"
  task backfill_trn_requests: :environment do
    count = DataMigrations::BackfillTrnRequests.new.call
    puts "Backfilled trn_requests: #{count}" unless Rails.env.test?
  end
end
