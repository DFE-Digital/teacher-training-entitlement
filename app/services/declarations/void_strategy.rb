module Declarations
  class VoidStrategy
    def self.for(declaration:, reason: nil)
      if declaration.paid_state?
        Clawback.new(declaration:, reason:)
      else
        Void.new(declaration:, reason:)
      end
    end
  end
end
