module DataMigrations
  class BackfillTrnRequests
    def call
      count = 0

      Teacher.where(trn: [nil, ""], archived_at: nil).where.not(one_login_id: [nil, ""]).find_each do |teacher|
        next if TrnRequest.exists?(teacher_id: teacher.id)

        TrnRequest.create!(
          teacher:,
          one_login_subject: teacher.one_login_id,
          refresh_token: teacher.refresh_token,
          refresh_token_updated_at: teacher.refresh_token_updated_at,
          activation_requested_at: teacher.trn_requested_at,
        )
        count += 1
      end

      count
    end
  end
end
