class BackfillTrnRequests < ActiveRecord::Migration[8.1]
  def up
    backfill_path = Rails.root.join("lib/data_migrations/backfill_trn_requests.rb")
    return unless backfill_path.exist?

    require backfill_path
    DataMigrations::BackfillTrnRequests.new.call
  end

  def down
    # Data backfill is idempotent and teacher columns remain intact as fallback.
  end
end
