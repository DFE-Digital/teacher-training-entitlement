class RegistrationPeriod < ApplicationRecord
  # model_name is overridden below, so the table name must be explicit
  self.table_name = "registration_periods"

  # Keeps the admin routes, form params and i18n keys that still use "cohort"
  def self.model_name
    ActiveModel::Name.new(self, nil, "Cohort")
  end

  # ecf_id is being dropped in a later deploy
  self.ignored_columns += %w[ecf_id]

  before_validation :set_identifier
  before_validation :set_description, on: :create

  has_many :course_cohorts, foreign_key: :cohort_id, inverse_of: :cohort, dependent: :destroy
  has_many :courses, through: :course_cohorts
  has_many :schedules, through: :course_cohorts

  validates :start_year,
            presence: true,
            numericality: {
              greater_than_or_equal_to: 2021,
              less_than: 2035,
            }

  validates :description,
            presence: true,
            uniqueness: { case_sensitive: false },
            length: { within: 5..50 }

  validates :registration_starts_at, presence: true
  validates :identifier, presence: true
  validate :identifier_is_unique
  validates :funding_cap, inclusion: { in: [true, false] }

  scope :order_by_latest, -> { order(registration_starts_at: :desc) }
  scope :order_by_oldest, -> { order(registration_starts_at: :asc) }

  scope :prior_to, lambda { |cohort|
    where(registration_starts_at: ...cohort.registration_starts_at)
  }

  def self.current(timestamp = Time.zone.today)
    order(registration_starts_at: :desc).where(registration_starts_at: ..timestamp).first!
  end

  def self.identifier_for(start_year:, registration_starts_at:)
    [start_year, registration_starts_at.strftime("%B")].join("-").downcase
  end

  def registration_open?
    Time.zone.today >= registration_starts_at &&
      (registration_ends_at.nil? || Time.zone.today <= registration_ends_at)
  end

  def registration_upcoming?
    registration_starts_at > Time.zone.today
  end

  def name
    description
  end

  def registration_period
    [
      registration_starts_at.to_fs(:govuk_short),
      registration_ends_at&.to_fs(:govuk_short) || "[no end date]",
    ].join(" - ")
  end

private

  def set_identifier
    return if registration_starts_at.blank?

    self.identifier = self.class.identifier_for(start_year:, registration_starts_at:)
  end

  def set_description
    return if description.present? || registration_starts_at.blank?

    self.description = [registration_starts_at.strftime("%B"), start_year].join(" ")
  end

  def identifier_is_unique
    return if identifier.blank?

    duplicate = self.class.where.not(id:).where("LOWER(identifier) = ?", identifier.downcase).exists?
    return unless duplicate

    errors.add(:identifier, :taken, cohort_start: registration_starts_at.strftime("%b %Y"))
  end
end
