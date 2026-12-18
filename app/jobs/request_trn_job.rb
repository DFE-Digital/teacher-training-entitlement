class RequestTrnJob < ApplicationJob
  class RefreshTokenError < StandardError; end

  discard_on ActiveJob::DeserializationError
  retry_on RefreshTokenError, wait: :polynomially_longer, attempts: 5

  def perform(record)
    # TODO: Remove Teacher fallback after deploy once in-flight jobs have drained
    trn_request = record.is_a?(Teacher) ? record.trn_request : record
    return unless trn_request&.can_request_trn?

    # Get fresh access token
    tokens = TeacherAuth::RefreshToken.new(trn_request.refresh_token).call

    if tokens == :invalid_token
      with_pending_trn_request(trn_request, &:clear_auth_tokens!)
      return
    end

    raise RefreshTokenError, "Failed to refresh token for TRN request #{trn_request.id}" unless tokens

    # Request TRN activation
    result = TeacherAuth::ActivateTrn.new(tokens[:access_token]).call

    if result && result[:trn].present?
      resolve_trn(trn_request, trn: result[:trn])
    else
      record_pending_activation(trn_request, tokens:)
    end
  end

private

  def with_pending_trn_request(trn_request)
    ApplicationRecord.transaction do
      locked = TrnRequest.lock.find_by(id: trn_request.id)
      return unless locked&.pending?

      yield locked
    end
  end

  def resolve_trn(trn_request, trn:)
    with_pending_trn_request(trn_request) do |locked|
      teacher = locked.teacher

      if teacher.archived?
        fail_resolution(locked, "TRN request teacher is archived")
      elsif teacher.trn.present? && teacher.trn != trn
        fail_resolution(locked, "Teacher already has a different TRN")
      else
        apply_resolution(locked, trn)
      end
    end
  end

  def apply_resolution(trn_request, trn)
    result = Teachers::ResolveTrn.new(teacher: trn_request.teacher, trn:).call

    case result.status
    when :assigned
      trn_request.reload.update!(activation_requested_at: Time.current) if trn_request.activation_requested_at.nil?
    when :merged
      # No-op: absorbed teacher and its TrnRequest were destroyed.
    else
      fail_resolution(trn_request, result.message)
    end
  end

  def fail_resolution(trn_request, message)
    trn_request.update!(
      refresh_token: nil,
      refresh_token_updated_at: nil,
      activation_requested_at: trn_request.activation_requested_at || Time.current,
    )

    Sentry.capture_message(
      "[RequestTrnJob] #{message}",
      level: :error,
      extra: { trn_request_id: trn_request.id, teacher_id: trn_request.teacher_id },
    )
  end

  def record_pending_activation(trn_request, tokens:)
    with_pending_trn_request(trn_request) do |locked|
      locked.update!(
        refresh_token: tokens[:refresh_token],
        refresh_token_updated_at: Time.current,
        activation_requested_at: locked.activation_requested_at || Time.current,
      )
    end
  end
end
