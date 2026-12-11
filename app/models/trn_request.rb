class TrnRequest < ApplicationRecord
  encrypts :refresh_token

  has_paper_trail ignore: %i[updated_at], skip: %i[refresh_token refresh_token_updated_at]

  belongs_to :teacher

  validates :one_login_subject, presence: true, uniqueness: true
  validates :teacher_id, uniqueness: true

  scope :pending, -> { where(completed_at: nil) }
  scope :with_refresh_token, -> { where.not(refresh_token: nil) }
  scope :requiring_token_refresh, lambda {
    pending
      .with_refresh_token
      .where("refresh_token_updated_at < ?", 1.day.ago)
      .where(activation_requested_at: nil)
  }
  scope :needing_activation_check, -> { pending.with_refresh_token.where.not(activation_requested_at: nil) }

  def completed?
    completed_at.present?
  end

  def pending?
    !completed?
  end

  def requires_token_refresh?
    pending? && teacher.trn.blank? && refresh_token.present? && activation_requested_at.blank?
  end

  def can_request_trn?
    pending? && teacher.trn.blank? && refresh_token.present?
  end

  def clear_auth_tokens!
    with_lock do
      return if completed?

      update!(refresh_token: nil, refresh_token_updated_at: nil)
    end
  end

  def complete!
    with_lock do
      return if completed?

      update!(
        completed_at: Time.current,
        refresh_token: nil,
        refresh_token_updated_at: nil,
      )
    end
  end
end
