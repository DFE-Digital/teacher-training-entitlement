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

        if trn_request.user.archived?
          webhook_message.mark_failed!("TRN request user is archived")
          return
        end

        if trn_request.user.trn.present? && trn_request.user.trn != trn
          webhook_message.mark_failed!("User already has a different TRN")
          return
        end

        if other_user_holds_trn?
          webhook_message.mark_failed!("TRN already belongs to another user")
          return
        end

        trn_request.user.update!(trn:)
        trn_request.complete!
        webhook_message.mark_processed!
      end
    end

  private

    attr_reader :webhook_message

    def trn_request
      @trn_request ||= TrnRequest.find_by(one_login_subject:)
    end

    def other_user_holds_trn?
      User.where(trn:, archived_at: nil).where.not(id: trn_request.user_id).exists?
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
