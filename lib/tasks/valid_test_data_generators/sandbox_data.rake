# frozen_string_literal: true

namespace :lead_providers do
  desc "seed good test data for lead providers for API testing"
  task :seed_statements_and_applications, %i[lead_provider_name number_of_participants cohort_description] => :environment do |_t, args|
    return unless Rails.env.in?(%w[development review sandbox])

    lead_provider = LeadProvider.find_by(name: args[:lead_provider_name])
    raise "LeadProvider not found: #{args[:lead_provider_name]}" if args[:lead_provider_name] && !lead_provider

    cohort = RegistrationPeriod.find_by(description: args[:cohort_description])
    raise "Cohort not found: #{args[:cohort_description]}" if args[:cohort_description] && !cohort

    Array.wrap(lead_provider || LeadProvider.all).each do |lp|
      Array.wrap(cohort || RegistrationPeriod.where(start_year: ..RegistrationPeriod.current.start_year)).each do |c|
        ValidTestDataGenerators::ApplicationsPopulater.populate(lead_provider: lp, cohort: c, number_of_participants: args[:number_of_participants]&.to_i || 100)
        ValidTestDataGenerators::PendingApplicationsPopulater.populate(lead_provider: lp, cohort: c, number_of_participants: args[:number_of_participants]&.to_i || 100)
        ValidTestDataGenerators::SandboxSharedData.populate(lead_provider: lp, cohort: c)
      end
    end
  end
end
