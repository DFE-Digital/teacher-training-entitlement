module Trs
  class TrnRequestCompletedProcessor
    def initialize(webhook_message)
      @webhook_message = webhook_message
    end

    def call
      return webhook_message.mark_failed!("Message has no trnRequest.oneLoginUserSubject") if one_login_subject.blank?
      return webhook_message.mark_failed!("Message has no trnRequest.trn") if trn.blank?
      return webhook_message.mark_failed!("No TRN request found with this One Login subject") unless trn_request

      ApplicationRecord.transaction do
        trn_request.lock!

        if trn_request.completed?
          webhook_message.mark_processed!("TRN request already completed")
          return
        end

        if trn_request.teacher.archived?
          webhook_message.mark_failed!("TRN request teacher is archived")
          return
        end

        if trn_request.teacher.trn.present? && trn_request.teacher.trn != trn
          webhook_message.mark_failed!("Teacher already has a different TRN")
          return
        end

        if other_teacher_holds_trn?
          webhook_message.mark_failed!("TRN already belongs to another teacher")
          return
        end

        trn_request.teacher.update!(trn:)
        trn_request.complete!
        webhook_message.mark_processed!
      end
    end

  private

    attr_reader :webhook_message

    def trn_request
      @trn_request ||= TrnRequest.find_by(one_login_subject:)
    end

    def other_teacher_holds_trn?
      Teacher.where(trn:, archived_at: nil).where.not(id: trn_request.teacher_id).exists?
    end

    def one_login_subject
      trn_request_payload["oneLoginUserSubject"]
    end

    def trn
      trn_request_payload["trn"]
    end

    def trn_request_payload
      webhook_message.message["trnRequest"] || {}
    end
  end
end
