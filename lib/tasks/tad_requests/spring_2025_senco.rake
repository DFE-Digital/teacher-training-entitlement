namespace :tad_requests do
  desc "Generate TAD request for Spring 2025 for SENCO"

  task spring_2025_senco: :environment do
    cohort = RegistrationPeriod.find_by!(start_year: 2025, registration_starts_at: Date.new(2025, 4, 1)..Date.new(2025, 4, 30))

    File.open("tmp/spring_2025_senco.csv", "w") do |f|
      exporter = Exporters::TadSencoDataRequest.new(cohort:, file: f)
      exporter.call
    end
  end
end
