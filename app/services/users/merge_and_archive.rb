# frozen_string_literal: true

module Users
  class MergeAndArchive
    include ActiveModel::Model
    include ActiveModel::Attributes

    attribute :user_to_merge
    attribute :user_to_keep
    attribute :set_one_login_id, :boolean, default: false
    attribute :logger, default: -> { Rails.logger }
    private :user_to_merge, :user_to_keep, :set_one_login_id

    def call(dry_run: true)
      logger.info "Dry Run" if dry_run

      ApplicationRecord.transaction do
        move_trn_request(from_user: user_to_merge, to_user: user_to_keep)
        move_applications(from_user: user_to_merge, to_user: user_to_keep)
        move_participant_id_changes(from_user: user_to_merge, to_user: user_to_keep)
        user_to_keep.participant_id_changes.find_or_create_by!(from_participant_id: user_to_merge.ecf_id, to_participant_id: user_to_keep.ecf_id)
        one_login_id_to_keep = user_to_merge.one_login_id if user_to_merge.one_login_id.present? && user_to_keep.one_login_id.blank?

        logger.info("Archiving user ID=#{user_to_merge.id}")
        Users::Archiver.new(user: user_to_merge.reload).archive!

        if one_login_id_to_keep && set_one_login_id
          logger.info("Setting one_login_id=#{one_login_id_to_keep} on user ID=#{user_to_keep.id}")
          user_to_keep.update!(one_login_id: one_login_id_to_keep)
        end

        raise ActiveRecord::Rollback if dry_run
      end
    end

  private

    def move_applications(from_user:, to_user:)
      from_user.applications.each do |application|
        logger.info("Moving application ID=#{application.id} from user ID=#{from_user.id} to user ID=#{to_user.id}")
        application.update!(user: to_user)
      end
    end

    def move_participant_id_changes(from_user:, to_user:)
      if from_user.participant_id_changes.any?
        logger.info("Moving participant ID changes IDs=#{from_user.participant_id_changes.pluck(:id)} from user ID=#{from_user.id} to user ID=#{to_user.id}")
        from_user.participant_id_changes.update!(user: to_user)
      end
    end

    def move_trn_request(from_user:, to_user:)
      trn_request = from_user.trn_request
      return unless trn_request

      retained_one_login_id = to_user.one_login_id.presence || (from_user.one_login_id if set_one_login_id)

      if to_user.trn.blank? && to_user.trn_request.nil? && trn_request.one_login_subject == retained_one_login_id
        logger.info("Moving TRN request ID=#{trn_request.id} from user ID=#{from_user.id} to user ID=#{to_user.id}")
        trn_request.update!(user: to_user)
      else
        logger.info("Destroying TRN request ID=#{trn_request.id} from user ID=#{from_user.id}")
        trn_request.destroy!
      end
    end
  end
end
