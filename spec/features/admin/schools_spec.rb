require "rails_helper"

RSpec.feature "Listing and viewing schools", type: :feature do
  include Helpers::AdminLogin

  let(:schools_per_page) { Pagy::DEFAULT[:limit] }

  before do
    sign_in_as(create(:admin))
  end

  context "when viewing all schools" do
    let!(:first_school) { create(:institution, :with_address, name: "AAAA First School") }

    before do
      create_list(:institution, schools_per_page, :with_address)
      visit(admin_schools_path)
    end

    scenario "viewing the list of schools" do
      expect(page).to have_css("h1", text: "Workplaces")

      Institution.order(:name).limit(schools_per_page).each do |institution|
        expect(page).to have_text(institution.name)
      end

      expect(page).to have_css(".govuk-pagination__item--current", text: 1)
    end

    scenario "navigating to the second page of schools" do
      click_on("Next")

      expect(page).to have_css("table.govuk-table tbody tr", count: 1)
      expect(page).to have_css(".govuk-pagination__item--current", text: "2")
    end

    scenario "viewing school details" do
      within first("tbody tr.govuk-table__row") do |_row|
        expect(find("td:nth-child(1)")).to have_text(first_school.name)
        expect(find("td:nth-child(2)")).to have_text(first_school.institution_type)
        expect(find("td:nth-child(3)")).to have_text(first_school.id)
        expect(find("td:nth-child(4)")).to have_text(first_school.urn)
        expect(find("td:nth-child(5)").text).to match(first_school.postcode)
      end
    end
  end

  context "when searching for workplace" do
    let(:school_name) { "School 1" }
    let(:school_urn)  { "123" }

    let(:school) { create(:institution, :with_address, name: school_name, institution_reference_number: school_urn) }

    before do
      create(:institution, name: "School 2", institution_reference_number: "124")
      visit(admin_schools_path)
    end

    scenario "searching using urn" do
      fill_in("Find a workplace", with: school.name)
      click_button("Search")

      expect(page).to have_css("tbody tr.govuk-table__row", count: 1)

      within first("tbody tr.govuk-table__row") do |_row|
        expect(find("td:nth-child(1)")).to have_text(school.name)
      end
    end

    scenario "searching using name" do
      fill_in("Find a workplace", with: school.urn)
      click_button("Search")

      expect(page).to have_css("tbody tr.govuk-table__row", count: 1)

      within first("tbody tr.govuk-table__row") do |_row|
        expect(find("td:nth-child(1)")).to have_text(school.name)
      end
    end
  end
end
