# frozen_string_literal: true

module Participants
  class ChangeTrn
    include ActiveModel::Model
    include ActiveModel::Attributes
    include ActiveModel::Validations::Callbacks

    attribute :teacher
    attribute :trn

    before_validation :strip_trn_whitespace

    validates :teacher, presence: true
    validates :trn, valid_trn: true

    def change_trn
      return false if invalid?

      ApplicationRecord.transaction do
        teacher.trn_request&.lock!
        return false unless teacher.update(trn:, trn_lookup_status: nil)

        teacher.trn_request&.complete!
        true
      end
    end

  private

    def strip_trn_whitespace
      self.trn = trn&.gsub(" ", "")
    end
  end
end
