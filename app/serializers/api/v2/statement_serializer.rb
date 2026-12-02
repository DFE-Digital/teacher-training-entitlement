module API
  module V2
    # Minimal statement resource, expanded by the declarations endpoints.
    class StatementSerializer
      include JSONAPI::Serializer

      set_type :statement
      set_id :ecf_id

      attribute :academic_year
      attribute :state
    end
  end
end
