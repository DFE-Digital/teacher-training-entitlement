require "rails_helper"

RSpec.describe Registrations::CheckAnswersComponent, type: :component do
  let(:wizard) { double(course: nil, data: { steps: {} }) }
  let(:wizard_step) { double(wizard:) }

  it "shows an empty state when the wizard has no answers" do
    render_inline(described_class.new(wizard_step:))

    expect(page).to have_text("No answers have been captured yet.")
  end

  describe "workplace answer display" do
    let(:institution) do
      create(:school, name: "Example School", address_1: "1 Example Street", town: "London").institution
    end
    let(:step_definition) { Registrations::Steps::Shared::ChooseInstitution.new }
    let(:component) { described_class.new(wizard_step:) }

    it "shows the institution name and address instead of its ID" do
      expect(component.display_value(step_definition:, value: institution.id.to_s))
        .to eq(institution.name_with_address)
    end
  end
end
