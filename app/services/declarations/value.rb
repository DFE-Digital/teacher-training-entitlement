# frozen_string_literal: true

module Declarations
  # Works out what a declaration is worth, and keeps the parts so we can see how
  # the value was derived:
  #
  #   contract_value = teacher funding * milestone payment percentage
  #   uplift_value   = contract_value * uplift percentage of the application (from its lead provider)
  #                    (0 when the application is not funding uplift eligible, or its lead
  #                    provider has no uplift percentage)
  #   value          = contract_value + uplift_value
  #
  # Each part is rounded to pence. Applications without a funded place are worth 0.
  class Value
    def initialize(application:, milestone:)
      @application = application
      @milestone = milestone
    end

    def attributes
      { contract_value:, uplift_value:, value: }
    end

    def contract_value
      return 0 unless application.funded_place
      return 0 unless milestone&.payment_percentage

      @contract_value ||= (application.contract.teacher_funding * milestone.payment_percentage).round(2)
    end

    def uplift_value
      return 0 unless application.funding_uplift_eligible?

      uplift_percentage = application.uplift_percentage
      return 0 if uplift_percentage.nil?

      (contract_value * uplift_percentage).round(2)
    end

    def value
      contract_value + uplift_value
    end

  private

    attr_reader :application, :milestone
  end
end
