# frozen_string_literal: true

module Teachers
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
      find_or_create_teacher.tap do |teacher|
        PaperTrail.request(whodunnit: "Public User #{teacher.id}") { teacher.copy_email_to_applications! }
      end
    end

  private

    def find_or_create_teacher
      teacher_matched_using_trn = matching_teachers.first

      if teacher_matched_using_trn
        merge_and_archive_clashing_email_teacher(teacher_matched_using_trn)
        update_teacher_and_sync_trn_request(
          teacher_matched_using_trn,
          one_login_id:,
          provider: Omniauth::Strategies::TeacherAuth::NAME,
          email:,
          full_name:,
          feature_flag_id:,
        )
        merge_and_archive_other_teachers(teacher_matched_using_trn, matching_teachers[1..])
        return teacher_matched_using_trn
      end

      teacher_matched_using_one_login_id = Teacher.find_by(provider: Omniauth::Strategies::TeacherAuth::NAME, one_login_id:)

      if teacher_matched_using_one_login_id
        merge_and_archive_clashing_email_teacher(teacher_matched_using_one_login_id)
        update_teacher_and_sync_trn_request(teacher_matched_using_one_login_id, teacher_attributes)
        return teacher_matched_using_one_login_id
      end

      merge_and_archive_clashing_email_teacher(nil)
      ApplicationRecord.transaction do
        teacher = create_teacher_with_provider_data
        sync_trn_request(teacher)
        teacher
      end
    end

    def matching_teachers
      return [] if trn.blank?

      @matching_teachers ||= Teacher.where(trn:, archived_at: nil).order(updated_at: :desc).to_a
    end

    def merge_and_archive_other_teachers(teacher_to_keep, teachers_to_merge)
      teachers_to_merge.each do |teacher_to_merge|
        Teachers::MergeAndArchive.new(teacher_to_merge:, teacher_to_keep:).call(dry_run: false)
      end
    end

    def merge_and_archive_clashing_email_teacher(teacher_to_keep)
      clashing_teacher = Teacher.find_by(email:)
      return if clashing_teacher.nil? || clashing_teacher == teacher_to_keep

      if teacher_to_keep && clashing_teacher.trn.blank?
        Teachers::MergeAndArchive.new(teacher_to_merge: clashing_teacher, teacher_to_keep:).call(dry_run: false)
      else
        Teachers::Archiver.new(teacher: clashing_teacher).archive!
      end
    end

    def create_teacher_with_provider_data
      Teacher.create!(
        one_login_id:,
        provider: Omniauth::Strategies::TeacherAuth::NAME,
        date_of_birth:,
        **teacher_attributes,
      )
    end

    def teacher_attributes
      attrs = { email:, full_name:, feature_flag_id: }
      attrs[:trn] = trn if trn.present?
      attrs
    end

    def update_teacher_and_sync_trn_request(teacher, attrs)
      ApplicationRecord.transaction do
        if trn.present?
          trn_request = find_open_trn_request(teacher)
          trn_request&.lock!
          teacher.update!(attrs)
          trn_request&.complete!
        else
          teacher.trn_request&.lock!
          teacher.update!(attrs)
          open_or_refresh_trn_request(teacher)
        end
      end
    end

    def sync_trn_request(teacher)
      if trn.present?
        trn_request = find_open_trn_request(teacher)
        trn_request&.complete!
      else
        open_or_refresh_trn_request(teacher)
      end
    end

    def find_open_trn_request(teacher)
      TrnRequest.pending.find_by(one_login_subject: one_login_id) ||
        teacher.trn_request&.then { |request| request if request.pending? }
    end

    def open_or_refresh_trn_request(teacher)
      return if teacher.trn.present?

      trn_request = teacher.trn_request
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
        TrnRequest.joins(:teacher).where.not(teachers: { archived_at: nil }).find_by(one_login_subject: one_login_id)&.destroy!

        teacher.create_trn_request!(
          one_login_subject: one_login_id,
          refresh_token:,
          refresh_token_updated_at: (Time.current if refresh_token.present?),
        )
      end
    end
  end
end
