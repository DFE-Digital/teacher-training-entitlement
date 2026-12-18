class RefreshTeacherTokenJob < ApplicationJob
  discard_on ActiveJob::DeserializationError

  def perform(record)
    # TODO: Remove Teacher fallback after deploy once in-flight jobs have drained
    trn_request = record.is_a?(Teacher) ? record.trn_request : record
    return unless trn_request&.requires_token_refresh?

    result = TeacherAuth::RefreshToken.new(trn_request.refresh_token).call

    if result == :invalid_token
      trn_request.clear_auth_tokens!
      return
    end

    return unless result

    trn_request.with_lock do
      return unless trn_request.requires_token_refresh?

      trn_request.update!(
        refresh_token: result[:refresh_token],
        refresh_token_updated_at: Time.current,
      )
    end
  end
end
