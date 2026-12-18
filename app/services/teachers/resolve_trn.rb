# frozen_string_literal: true

module Teachers
  class ResolveTrn
    ADVISORY_LOCK_NAMESPACE = 5_526_094 # 0x54524e ("TRN")

    Result = Data.define(:status, :teacher, :message) do
      def resolved? = assigned? || merged?
      def assigned? = status == :assigned
      def merged? = status == :merged
      def failed? = !resolved?
    end

    def initialize(teacher:, trn:)
      @teacher = teacher
      @trn = trn
    end

    def call
      ApplicationRecord.transaction do
        trn_request = TrnRequest.lock.find_by(teacher_id: teacher.id)
        acquire_trn_lock!

        case active_teachers_with_trn
        in []
          assign_trn(trn_request)
        in [target]
          merge_into(target)
        else
          multiple_teachers_result
        end
      end
    end

  private

    attr_reader :teacher, :trn

    def acquire_trn_lock!
      sql = ActiveRecord::Base.sanitize_sql_array(
        ["SELECT pg_advisory_xact_lock(?, hashtext(?))", ADVISORY_LOCK_NAMESPACE, trn.to_s],
      )
      ApplicationRecord.connection.execute(sql)
    end

    def active_teachers_with_trn
      Teacher.where(trn:, archived_at: nil).where.not(id: teacher.id).order(:id).to_a
    end

    def assign_trn(trn_request)
      locked_teacher = Teacher.lock.find(teacher.id)

      locked_teacher.update!(trn:)
      trn_request&.complete!

      Result.new(status: :assigned, teacher: locked_teacher, message: nil)
    end

    def merge_into(target_teacher)
      locked_teachers = Teacher.where(id: [teacher.id, target_teacher.id].sort).order(:id).lock.index_by(&:id)
      from = locked_teachers.fetch(teacher.id)
      to = locked_teachers.fetch(target_teacher.id)

      if course_cohort_clash?(from, to)
        return Result.new(
          status: :course_cohort_clash,
          teacher: from,
          message: "Both teachers have an application for the same course and cohort",
        )
      end

      move_applications(from:, to:)
      move_participant_id_changes(from:, to:)
      to.participant_id_changes.find_or_create_by!(
        from_participant_id: from.ecf_id,
        to_participant_id: to.ecf_id,
      )
      from_id = from.id
      from.reload.destroy!

      Result.new(
        status: :merged,
        teacher: to,
        message: "Merged teacher #{from_id} into teacher #{to.id}",
      )
    end

    def multiple_teachers_result
      Result.new(
        status: :multiple_teachers_with_trn,
        teacher:,
        message: "Multiple active teachers already hold this TRN",
      )
    end

    def course_cohort_clash?(from, to)
      from_course_cohort_ids = from.applications.pluck(:course_cohort_id).compact
      return false if from_course_cohort_ids.empty?

      to.applications.where(course_cohort_id: from_course_cohort_ids).exists?
    end

    def move_applications(from:, to:)
      from.applications.find_each do |application|
        application.teacher = to
        application.save!(validate: false)
      end
    end

    def move_participant_id_changes(from:, to:)
      from.participant_id_changes.find_each do |participant_id_change|
        participant_id_change.update!(teacher: to)
      end
    end
  end
end
