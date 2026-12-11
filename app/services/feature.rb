class Feature
  REGISTRATION_OPEN_DATE = Time.zone.parse("6 June 2022 12:00")

  REGISTRATION_OPEN = "Registration open".freeze
  REGISTRATION_DISABLED = "Registration disabled".freeze
  CLOSED_REGISTRATION_ENABLED = "Closed registration enabled".freeze
  DFE_ANALYTICS_ENABLED = "DfE Analytics Enabled".freeze
  MAINTENANCE_BANNER = "Maintenance banner".freeze
  LP_TRANSFERRED_DECLARATIONS_VISIBILITY = "Lead provider transferred declarations visibility".freeze
  API_V2_ENABLED = "API V2 enabled".freeze
  NEW_RECEPTION_REGISTRATION_JOURNEY = "New reception registration journey".freeze

  # This constant 'registers' all the feature flags we are using. We must not use a feature flag that is
  # not included in this array. This approach will make tracking feature flags much easier.
  FEATURE_FLAG_KEYS = [
    REGISTRATION_OPEN,
    CLOSED_REGISTRATION_ENABLED,
    MAINTENANCE_BANNER,
    DFE_ANALYTICS_ENABLED,
    LP_TRANSFERRED_DECLARATIONS_VISIBILITY,
    API_V2_ENABLED,
    NEW_RECEPTION_REGISTRATION_JOURNEY,
  ].freeze

  class << self
    def initialize_feature_flags
      FEATURE_FLAG_KEYS.each do |feature_flag_key|
        Flipper.add(feature_flag_key)
      end

      redundant.each(&:remove)
    end

    def registration_closed?(teacher)
      !Flipper.enabled?(REGISTRATION_OPEN, teacher)
    end

    def registration_disabled?
      Flipper.enabled?(REGISTRATION_DISABLED)
    end

    def registration_enabled?
      !Flipper.enabled?(REGISTRATION_DISABLED)
    end

    def new_reception_registration_journey?
      Flipper.enabled?(NEW_RECEPTION_REGISTRATION_JOURNEY)
    end

    def disable_registration!
      Flipper.enable(REGISTRATION_DISABLED)
    end

    def enable_registration!
      Flipper.disable(REGISTRATION_DISABLED)
    end

    def maintenance_banner_enabled?
      Flipper.enabled?(MAINTENANCE_BANNER)
    end

    def dfe_analytics_enabled?
      Flipper.enabled?(DFE_ANALYTICS_ENABLED)
    end

    def lp_transferred_declarations_visibility?
      Flipper.enabled?(LP_TRANSFERRED_DECLARATIONS_VISIBILITY)
    end

    def api_v2_enabled?
      Flipper.enabled?(API_V2_ENABLED)
    end

  private

    def redundant
      Flipper.features.reject { _1.name.in? FEATURE_FLAG_KEYS }
    end
  end
end
