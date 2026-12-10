module Registrations
  module Steps
    module Shared
      class ChooseInstitution < Step
        attribute :requires_answer, :boolean, default: true
        attribute :no_js_institution_search, :string

        def self.permitted_params = %i[step_answer no_js_institution_search]

        def institution_options
          return Institution.none if no_js_institution_search.blank?

          @institution_options ||= Institution
            .where(institutionable_type: %w[School LocalAuthority])
            .open_school_or_non_school
            .search(no_js_institution_search)
            .limit(10)
        end

        # Keep the applicant on this step when a no-JavaScript search submits
        # a query without selecting an institution, for example:
        #   { no_js_institution_search: "Example Primary School" }
        # A selected result submits its institution ID as `step_answer`, so the
        # wizard can continue. Before re-rendering, clear any answer restored
        # from the state store; if the search has no matches, add an error
        # beside the search field.
        def should_re_render_form?
          submitted_step_answer = wizard.current_step_params[:step_answer]
          searching_for_institution = no_js_institution_search.present? && submitted_step_answer.blank?
          return false unless searching_for_institution

          if no_js_institution_search.present? && institution_options.blank?
            errors.add(
              :no_js_institution_search,
              "No schools with the name #{no_js_institution_search} were found, please try again",
            )
          end

          self.step_answer = nil
          true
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
