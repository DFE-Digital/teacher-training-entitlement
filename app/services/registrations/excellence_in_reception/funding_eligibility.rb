module Registrations
  module ExcellenceInReception
    class FundingEligibility
      def initialize(wizard:)
        @wizard = wizard
      end

      attr_reader :wizard

      def call
        wizard.state_store.write("funding_eligibility_result" => funding_eligibility_result)
      end

    private

      def users
        return User.where(trn:) if trn.present?

        User.where(one_login_id:)
      end

      def previously_funded?
        accepted_applications.any?
      end

      def accepted_applications
        users.flat_map do |user|
          user.applications
              .has_been_accepted
              .eligible_for_funding
              .where(funded_place: [nil, true])
        end
      end

      def funding_eligibility_result
        state_store = wizard.state_store
        return Registrations::FundingEligibilityConstants::NOT_IN_ENGLAND if state_store["teacher_catchment"] == Institution::OTHER

        institution = Institution.find_by(id: state_store["institution_id"]) if state_store["institution_id"].present?
        return Registrations::FundingEligibilityConstants::NOT_IN_ENGLAND if institution && !institution.in_england?
        return Registrations::FundingEligibilityConstants::PREVIOUSLY_FUNDED if previously_funded?
        return Registrations::FundingEligibilityConstants::INELIGIBLE_SETTING unless institution

        institution.eligible_establishment? ? Registrations::FundingEligibilityConstants::FUNDED : Registrations::FundingEligibilityConstants::INELIGIBLE_SETTING
      end

      def trn
        wizard.current_teacher&.trn
      end

      def one_login_id
        wizard.current_teacher&.one_login_id
      end
    end
  end
end
