module DataMigrations
  class BackfillTrnRequests
    def call
      count = 0

      User.where(trn: [nil, ""], archived_at: nil).where.not(one_login_id: [nil, ""]).find_each do |user|
        next if TrnRequest.exists?(user_id: user.id)

        TrnRequest.create!(
          user:,
          one_login_subject: user.one_login_id,
          refresh_token: user.refresh_token,
          refresh_token_updated_at: user.refresh_token_updated_at,
          activation_requested_at: user.trn_requested_at,
        )
        count += 1
      end

      count
    end
  end
end
