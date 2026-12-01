module Questionnaires
  class SearchResult < Base
    def self.permitted_params
      %i[]
    end

    def next_step
      :possible_funding
    end

    def previous_step
      :choose_school
    end

    def questions
      [
        QuestionTypes::RadioButtonGroup.new(
          name: :search_result,
          options:,
        ),
      ]
    end

    def options
      results = Institution.open
                  .search(institution_name, location:)
                  .limit(10).map do |institution|
        build_option_struct(value: institution.id, label: institution.name, hint: address(institution))
      end
      Array(results)
    end

    def institution_name
      wizard.store["institution_name"]
    end

    def location
      wizard.store["institution_location"]
    end

    def address(institution)
      [
        institution.address_string,
        institution.institution_type&.humanize,
      ].join(" ")
    end
  end
end
