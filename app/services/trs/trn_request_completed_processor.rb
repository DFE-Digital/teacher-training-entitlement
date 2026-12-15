module Trs
  class TrnRequestCompletedProcessor
    def initialize(webhook_message)
      @webhook_message = webhook_message
    end

    def call
      return webhook_message.mark_failed!("Message has no trnRequest.oneLoginUserSubject") if one_login_subject.blank?
      return webhook_message.mark_failed!("Message has no trnRequest.trn") if trn.blank?

      ApplicationRecord.transaction do
        trn_request = TrnRequest.lock.find_by(one_login_subject:)
        unless trn_request
          handle_missing_trn_request
          return
        end

        if trn_request.completed?
          webhook_message.mark_processed!("TRN request already completed")
          return
        end

        teacher = trn_request.teacher

        if teacher.archived?
          webhook_message.mark_failed!("TRN request teacher is archived")
          return
        end

        if teacher.trn.present? && teacher.trn != trn
          webhook_message.mark_failed!("Teacher already has a different TRN")
          return
        end

        result = Teachers::ResolveTrn.new(teacher:, trn:).call

        if result.resolved?
          webhook_message.mark_processed!(result.message)
        else
          webhook_message.mark_failed!(result.message)
        end
      end
    end

  private

    attr_reader :webhook_message

    def handle_missing_trn_request
      if Teacher.where(trn:, archived_at: nil).exists?
        webhook_message.mark_processed!("TRN already recorded on a teacher")
      else
        webhook_message.mark_failed!("No TRN request found with this One Login subject")
      end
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
