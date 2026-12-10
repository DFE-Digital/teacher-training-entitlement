require "rails_helper"

RSpec.feature "admin management", type: :feature do
  include Helpers::AdminLogin

  let(:super_admin) { create(:super_admin) }

  before { sign_in_as(super_admin) }

  scenario "adding a new admin" do
    given_i_am_on_the_admin_index
    click_link("Add new admin")
    and_i_should_be_on_the_add_new_admin_page

    when_i_fill_in_the_new_admin_form_with(full_name: "Joey Joe", email: "joey-joe@shabadoo.org")
    click_button("Add admin")

    then_the_latest_admin_has_the_correct_details(full_name: "Joey Joe", email: "joey-joe@shabadoo.org")
  end

  scenario "deleting an admin" do
    given_the_following_admin_exists(full_name: "Person who shall be deleted")
    and_i_am_on_the_admin_index

    when_i_click_the_delete_link_for(full_name: "Person who shall be deleted")

    then_the_admin_record_should_have_been_deleted_for(full_name: "Person who shall be deleted")
  end

  scenario "showing when admins last signed in" do
    admin_with_sign_in = create(:admin, full_name: "Admin with sign-in", last_signed_in_at: Time.zone.parse("2026-02-03 15:04"))
    admin_without_sign_in = create(:admin, full_name: "Admin without sign-in")

    given_i_am_on_the_admin_index

    expect(admin_row(admin_with_sign_in)).to have_text("3 Feb 2026 3:04pm")
    expect(admin_row(admin_without_sign_in)).to have_text("Not recorded")
  end

  def given_i_am_on_the_admin_index
    visit(admin_settings_admins_path)
  end
  alias_method :and_i_am_on_the_admin_index, :given_i_am_on_the_admin_index

  def given_the_following_admin_exists(**kwargs)
    FactoryBot.create(:admin, **kwargs)
  end

  def and_i_should_be_on_the_add_new_admin_page
    expect(page).to have_current_path(new_admin_settings_admin_path)
  end

  def then_the_latest_admin_has_the_correct_details(full_name:, email:)
    AdminUser.last.tap do |admin|
      expect(admin.full_name).to eql(full_name)
      expect(admin.email).to eql(email)
    end
  end

  def when_i_fill_in_the_new_admin_form_with(full_name:, email:)
    fill_in("Full name", with: full_name)
    fill_in("Email address", with: email)
  end

  def and_i_select_them_from_the_list_of_admins(email:)
    click_link(email)
  end

  def when_i_change_their_full_name_to(full_name)
    fill_in("Full name", with: full_name)
  end

  def when_i_change_their_email_to(email)
    fill_in("Email address", with: email)
  end

  def when_i_click_the_delete_link_for(full_name:)
    row = page.find(:xpath, "//td[text()='#{full_name}']/..")

    row.find("a", text: "Delete").click
  end

  def admin_row(admin)
    page.find(:xpath, "//td[text()='#{admin.full_name}']/..")
  end

  def then_the_admin_record_should_have_been_deleted_for(full_name:)
    expect(page).to have_current_path(admin_settings_admins_path)
    expect(page).to have_content("#{full_name} deleted")
  end
end
