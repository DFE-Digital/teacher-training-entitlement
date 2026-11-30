module Registrations
  module Steps
    module Shared
      class ChooseInstitution < Step
        attribute :requires_answer, :boolean, default: true
      end
    end
  end
end
