class RequestTrnJob < ApplicationJob
  class RefreshTokenError < StandardError; end

  retry_on RefreshTokenError, wait: :polynomially_longer, attempts: 5

  def perform(record)
    # TODO: Remove Teacher fallback after deploy once in-flight jobs have drained
    trn_request = record.is_a?(Teacher) ? record.trn_request : record
    return unless trn_request&.can_request_trn?

    # Get fresh access token
    tokens = TeacherAuth::RefreshToken.new(trn_request.refresh_token).call

    if tokens == :invalid_token
      trn_request.clear_auth_tokens!
      return
    end

    raise RefreshTokenError, "Failed to refresh token for TRN request #{trn_request.id}" unless tokens

    # Request TRN activation
    result = TeacherAuth::ActivateTrn.new(tokens[:access_token]).call

    ApplicationRecord.transaction do
      trn_request.lock!
      return if trn_request.completed?

      activation_requested_at = trn_request.activation_requested_at || Time.current

      if result && result[:trn].present?
        trn_request.teacher.update!(trn: result[:trn])
        trn_request.update!(
          activation_requested_at:,
          completed_at: Time.current,
          refresh_token: nil,
          refresh_token_updated_at: nil,
        )
      else
        trn_request.update!(
          refresh_token: tokens[:refresh_token],
          refresh_token_updated_at: Time.current,
          activation_requested_at:,
        )
      end
    end
  end
end
