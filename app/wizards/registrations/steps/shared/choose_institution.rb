module Registrations
  module Steps
    module Shared
      class ChooseInstitution < Step
        attribute :requires_answer, :boolean, default: true
        attribute :institution_search, :string

        def institution_options
          return Institution.none if institution_search.blank?

          @institution_options ||= Institution
            .where(institutionable_type: %w[School LocalAuthority])
            .open_school_or_non_school
            .search(institution_search)
            .limit(10)
        end

        def selected_institution_display_value
          return if step_answer.blank? || step_answer == "other"

          Institution.find_by(id: step_answer)&.name_with_address
        end

        def display_answer_value(value:)
          return unless value.to_s.match?(/\A\d+\z/)

          Institution.find_by(id: value)&.name_with_address
        end
      end
    end
  end
end
