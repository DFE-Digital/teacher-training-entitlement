# frozen_string_literal: true

module Users
  class FindOrCreateFromTeacherAuth
    def initialize(provider_data:, feature_flag_id:)
      @one_login_id = provider_data.uid
      @trn = provider_data.extra.raw_info.trn
      @email = provider_data.info.email
      @feature_flag_id = feature_flag_id
      @full_name = provider_data.extra.raw_info.verified_name.join(" ")
      @date_of_birth = Date.parse(provider_data.extra.raw_info.verified_date_of_birth, "%Y-%m-%d")
      @refresh_token = provider_data.credentials&.refresh_token
    end

    attr_reader :one_login_id, :trn, :email, :full_name, :date_of_birth, :feature_flag_id, :refresh_token

    def call
      user_matched_using_trn = matching_users.first

      if user_matched_using_trn
        merge_and_archive_clashing_email_user(user_matched_using_trn)
        update_user_and_sync_trn_request(
          user_matched_using_trn,
          one_login_id:,
          provider: Omniauth::Strategies::TeacherAuth::NAME,
          email:,
          full_name:,
          feature_flag_id:,
        )
        merge_and_archive_other_users(user_matched_using_trn, matching_users[1..])
        return user_matched_using_trn
      end

      user_matched_using_one_login_id = User.find_by(provider: Omniauth::Strategies::TeacherAuth::NAME, one_login_id:)

      if user_matched_using_one_login_id
        merge_and_archive_clashing_email_user(user_matched_using_one_login_id)
        update_user_and_sync_trn_request(user_matched_using_one_login_id, user_attributes)
        return user_matched_using_one_login_id
      end

      merge_and_archive_clashing_email_user(nil)
      ApplicationRecord.transaction do
        user = create_user_with_provider_data
        sync_trn_request(user)
        user
      end
    end

  private

    def matching_users
      return [] if trn.blank?

      @matching_users ||= User.where(trn:, archived_at: nil).order(updated_at: :desc).to_a
    end

    def merge_and_archive_other_users(user_to_keep, users_to_merge)
      users_to_merge.each do |user_to_merge|
        Users::MergeAndArchive.new(user_to_merge:, user_to_keep:).call(dry_run: false)
      end
    end

    def merge_and_archive_clashing_email_user(user_to_keep)
      clashing_user = User.find_by(email:)
      return if clashing_user.nil? || clashing_user == user_to_keep

      if user_to_keep && clashing_user.trn.blank?
        Users::MergeAndArchive.new(user_to_merge: clashing_user, user_to_keep:).call(dry_run: false)
      else
        Users::Archiver.new(user: clashing_user).archive!
      end
    end

    def create_user_with_provider_data
      User.create!(
        one_login_id:,
        provider: Omniauth::Strategies::TeacherAuth::NAME,
        date_of_birth:,
        **user_attributes,
      )
    end

    def user_attributes
      attrs = { email:, full_name:, feature_flag_id: }
      attrs[:trn] = trn if trn.present?
      attrs
    end

    def update_user_and_sync_trn_request(user, attrs)
      ApplicationRecord.transaction do
        if trn.present?
          trn_request = find_open_trn_request(user)
          trn_request&.lock!
          user.update!(attrs)
          trn_request&.complete!
        else
          user.trn_request&.lock!
          user.update!(attrs)
          open_or_refresh_trn_request(user)
        end
      end
    end

    def sync_trn_request(user)
      if trn.present?
        trn_request = find_open_trn_request(user)
        trn_request&.complete!
      else
        open_or_refresh_trn_request(user)
      end
    end

    def find_open_trn_request(user)
      TrnRequest.pending.find_by(one_login_subject: one_login_id) ||
        user.trn_request&.then { |request| request if request.pending? }
    end

    def open_or_refresh_trn_request(user)
      return if user.trn.present?

      trn_request = user.trn_request
      if trn_request
        trn_request.with_lock do
          return if trn_request.completed?

          if refresh_token.present?
            trn_request.update!(
              refresh_token:,
              refresh_token_updated_at: Time.current,
            )
          end
        end
      else
        TrnRequest.joins(:user).where.not(users: { archived_at: nil }).find_by(one_login_subject: one_login_id)&.destroy!

        user.create_trn_request!(
          one_login_subject: one_login_id,
          refresh_token:,
          refresh_token_updated_at: (Time.current if refresh_token.present?),
        )
      end
    end
  end
end
