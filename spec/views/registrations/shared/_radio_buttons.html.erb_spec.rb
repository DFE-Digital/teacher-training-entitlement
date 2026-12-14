require "rails_helper"

RSpec.describe "registrations/shared/_radio_buttons.html.erb", type: :view do
  let(:disabled_hint) { "This provider is not delivering the selected course start date" }
  let(:step) do
    Registrations::Steps::Shared::RadioButtons.new(
      title: "Choose a provider",
      answers: [
        { name: "Available provider", value: "1", hint: "This provider is available" },
        { name: "Unavailable provider", value: "2", hint: disabled_hint, disabled: true },
      ],
    )
  end
  let(:template) { ActionView::Base.new(ActionView::LookupContext.new([]), {}, nil) }
  let(:form) { GOVUKDesignSystemFormBuilder::FormBuilder.new("registration", step, template, {}) }

  subject(:rendered_partial) do
    Capybara.string(render(partial: "registrations/shared/radio_buttons", locals: { form:, step: }))
  end

  it "renders enabled answers as selectable radio buttons" do
    expect(rendered_partial).to have_css('input[type="radio"][value="1"]:not([disabled])')
    expect(rendered_partial).to have_css(".govuk-hint", text: "This provider is available")
  end

  it "renders disabled answers with their explanatory hint" do
    expect(rendered_partial).to have_css('input[type="radio"][value="2"][disabled]')
    expect(rendered_partial).to have_css(".govuk-hint", text: disabled_hint)
  end
end
