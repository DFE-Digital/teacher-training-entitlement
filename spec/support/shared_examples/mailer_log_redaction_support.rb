RSpec.shared_examples "a mailer with redacted logs" do
  let(:io)  { StringIO.new }
  let(:log) { io.tap(&:rewind).read }

  # Test logging is :info (config/environments/test.rb), so raise this logger to :debug for "Delivered mail".
  around do |example|
    original_level = ActionMailer::Base.logger.level
    ActionMailer::Base.logger.level = :debug
    example.run
  ensure
    ActionMailer::Base.logger.level = original_level
  end

  before do
    SemanticLogger.add_appender(io:, level: :info)
    SemanticLogger.sync!

    mail.deliver_now
  end

  it "sends the email to the unredacted recipient" do
    expect(ActionMailer::Base.deliveries.last.to).to eq([to])
  end

  it "redacts the delivery log entry" do
    line = log.lines.find { _1.include? "Delivered mail" }

    expect(line).to be_present
    expect(line).not_to include(to)
    expect(line).to include("[FILTERED]")
  end
end
