module Registrations
  module Steps
    module Shared
      class RadioButtons < Step
        attribute :requires_answer, :boolean, default: true
      end
    end
  end
end
