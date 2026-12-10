require "rails_helper"

RSpec.describe Declaration, type: :model do
  subject(:declaration) { build(:declaration, application:, delivery_partner: nil) }

  let(:application) { create(:application, :accepted, course_cohort:) }
  let(:course_cohort) { create(:course_cohort, registration_period: cohort) }
  let(:cohort) { create(:cohort, registration_starts_at: Date.new(2023, 4, 1)) }

  describe "associations" do
    it { is_expected.to belong_to(:application) }
    it { is_expected.to belong_to(:lead_provider) }
    it { is_expected.to belong_to(:milestone).without_validating_presence }
    it { is_expected.to belong_to(:statement).without_validating_presence }
    it { is_expected.to belong_to(:superseded_by).optional }
    it { is_expected.to have_many(:outcomes).dependent(:destroy) }
    it { is_expected.to belong_to(:delivery_partner).without_validating_presence }
    it { is_expected.to belong_to(:secondary_delivery_partner).without_validating_presence }
    it { is_expected.to belong_to(:clawback_declaration).without_validating_presence }
    it { is_expected.to belong_to(:paid_declaration).without_validating_presence }

    context "with delivery partners" do
      subject do
        create(:declaration, application:,
                             lead_provider:,
                             milestone:,
                             delivery_partner: primary_partner,
                             secondary_delivery_partner: secondary_partner)
      end

      let(:application) { create(:application, :accepted) }
      let(:lead_provider) { application.lead_provider }
      let(:cohort) { application.registration_period }
      let(:milestone) { course_milestone(course_cohort.course, :started) }
      let(:primary_partner) { create(:delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}", lead_providers: { cohort => lead_provider }) }
      let(:secondary_partner) { create(:delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}", lead_providers: { cohort => lead_provider }) }

      it { is_expected.to have_attributes delivery_partner: primary_partner }
      it { is_expected.to have_attributes secondary_delivery_partner: secondary_partner }
      it { is_expected.to have_attributes delivery_partners: [primary_partner, secondary_partner] }

      context "without secondary partner" do
        subject { create(:declaration, application:, milestone:, lead_provider:, delivery_partner: primary_partner) }

        it { is_expected.to have_attributes delivery_partners: [primary_partner] }
      end
    end
  end

  describe "validations" do
    it { is_expected.to validate_numericality_of(:value).is_greater_than_or_equal_to(0).allow_nil }
    it { is_expected.to validate_presence_of(:declaration_type) }
    it { is_expected.to validate_inclusion_of(:declaration_type).in_array(described_class.declaration_types.values) }
    it { is_expected.to validate_presence_of(:declaration_date) }
    it { is_expected.to validate_uniqueness_of(:ecf_id).case_insensitive.with_message("ECF ID must be unique") }

    describe "value matches its parts" do
      before { declaration.assign_attributes(contract_value:, uplift_value:, value:) }

      let(:contract_value) { 400 }
      let(:uplift_value) { 40 }
      let(:value) { 440 }

      context "when the value is the contract value plus the uplift value" do
        it { is_expected.to be_valid }
      end

      context "when the value is not the contract value plus the uplift value" do
        let(:value) { 400 }

        it { is_expected.to have_error(:value, :does_not_match_parts, "The value must be the contract value plus the uplift value") }
      end

      context "when all the amounts are 0, like for a not funded declaration" do
        let(:contract_value) { 0 }
        let(:uplift_value) { 0 }
        let(:value) { 0 }

        it { is_expected.to be_valid }
      end
    end

    describe "amounts are never nil" do
      it { is_expected.to validate_presence_of(:value) }
      it { is_expected.to validate_presence_of(:contract_value) }
      it { is_expected.to validate_presence_of(:uplift_value) }
    end

    describe "milestone uniqueness" do
      let(:existing_declaration) { create(:declaration, :submitted, application:, delivery_partner: nil) }

      it "is invalid when another unique declaration state exists for the same application and milestone" do
        declaration = build(:declaration, :submitted, application: existing_declaration.application, milestone: existing_declaration.milestone, delivery_partner: nil)

        expect(declaration).to have_error(:milestone_id, :taken)
      end

      it "allows clawback declarations to use the same milestone as the paid declaration" do
        existing_declaration.update!(state: :paid)

        clawback_declaration = build(:clawback_declaration, paid_declaration: existing_declaration)

        expect(clawback_declaration).to be_valid
      end
    end

    context "with delivery_partners" do
      before do
        delivery_partner && old_cohort_partner
        application.course_cohort.course_cohort_providers.find_or_create_by!(lead_provider:)
      end

      let(:lead_provider) { create(:lead_provider) }
      let :delivery_partner do
        create :delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}", lead_providers: { application.registration_period => lead_provider }
      end
      let :second_partner do
        create :delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}", lead_providers: { application.registration_period => application.lead_provider }
      end
      let :old_cohort_partner do
        create :delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}", lead_providers: {
          create(:cohort, registration_starts_at: Date.new(2023, 4, 1)) => lead_provider,
        }
      end
      let(:application) { create(:application, :accepted, lead_provider:) }

      subject(:declaration) { build(:declaration, application:, lead_provider:, delivery_partner:) }

      it { is_expected.not_to validate_presence_of(:secondary_delivery_partner_id) }

      context "when the delivery partnership is archived" do
        before { delivery_partner.delivery_partnerships.each(&:archive!) }

        it "is rejected as not available" do
          declaration.valid?
          expect(declaration.errors).to include :delivery_partner_id
        end

        it "leaves an already persisted declaration valid and unchanged" do
          saved = create(:declaration, application:, lead_provider:, delivery_partner: nil)
          saved.update_column(:delivery_partner_id, delivery_partner.id)
          saved.reload

          expect(saved).to be_valid
          expect(saved.delivery_partner).to eq(delivery_partner)
        end
      end

      context "when no delivery partner provided" do
        subject(:declaration) { build(:declaration, application:, lead_provider:, delivery_partner: nil) }

        it { is_expected.not_to validate_absence_of(:delivery_partner_id) }
        it { is_expected.to validate_absence_of(:secondary_delivery_partner_id) }
      end

      describe "skipping validation for certain cases" do
        let(:declaration) { build(:declaration, application:, lead_provider:, milestone:, delivery_partner: nil) }
        let(:lead_provider) { create(:lead_provider) }
        let(:application) { create(:application, :accepted, course_cohort:, lead_provider:) }
        let(:cohort) { create(:cohort, registration_starts_at: Date.new(cohort_start_year, 4, 1)) }
        let(:course_cohort) { create(:course_cohort, registration_period: cohort) }
        let(:milestone) do
          course_cohort.course.milestones.find_or_create_by!(declaration_type: Milestone::STARTED) do |record|
            record.acceptance_window_start_offset = 0
            record.acceptance_window_end_offset = 1
          end
        end
        let(:cohort_start_year) { described_class::DELIVER_PARTNER_REQUIRED_FROM }

        context "with earlier cohort" do
          let(:cohort_start_year) { described_class::DELIVER_PARTNER_REQUIRED_FROM - 1 }

          it { is_expected.not_to validate_presence_of(:delivery_partner_id) }
          it { is_expected.not_to validate_presence_of(:secondary_delivery_partner_id) }
        end

        context "with later cohort" do
          let(:cohort_start_year) { described_class::DELIVER_PARTNER_REQUIRED_FROM + 1 }

          it { is_expected.not_to validate_presence_of(:delivery_partner_id) }
          it { is_expected.not_to validate_presence_of(:secondary_delivery_partner_id) }
        end

        context "without cohort set" do
          subject(:declaration) { build(:declaration, delivery_partner: nil, application: nil, milestone: nil, declaration_date: 1.day.ago) }

          it { is_expected.not_to validate_presence_of(:delivery_partner_id) }
          it { is_expected.not_to validate_presence_of(:secondary_delivery_partner_id) }
        end

        context "when changing declaration state" do
          subject do
            create(:declaration, application:, lead_provider:, milestone:, delivery_partner:)
              .tap(&:mark_eligible!)
              .reload
          end

          it { is_expected.to be_eligible_state }
        end

        context "with application from a non-english home nation" do
          subject do
            build(:declaration, milestone:, application:, delivery_partner: DeliveryPartner.first)
          end

          let(:institution) do
            create(:institution,
                   alpha3_country_code: Institution::UK_COUNTRY_CODE,
                   subdivision_code: Institution::WALES_SUBDIVISION_CODE)
          end
          let(:application) { create(:application, :accepted, course_cohort:, lead_provider:, institution:) }

          it { is_expected.not_to validate_presence_of(:delivery_partner) }
          it { is_expected.not_to validate_presence_of(:secondary_delivery_partner) }
          it { is_expected.to validate_absence_of(:delivery_partner_id).with_message(/outside of England/) }
          it { is_expected.to validate_absence_of(:secondary_delivery_partner_id).with_message(/outside of England/) }
        end
      end

      context "with existing declarations" do
        let(:cohort_start_year) { described_class::DELIVER_PARTNER_REQUIRED_FROM }
        let(:cohort) { create(:cohort, registration_starts_at: Date.new(cohort_start_year, 4, 1)) }
        let(:course_cohort) { create(:course_cohort, registration_period: cohort) }
        let(:milestone) do
          course_cohort.course.milestones.find_or_create_by!(declaration_type: Milestone::STARTED) do |record|
            record.acceptance_window_start_offset = 0
            record.acceptance_window_end_offset = 1
          end
        end

        subject(:declaration) { create(:declaration, application:, lead_provider:, milestone:, delivery_partner:) }

        before do
          declaration

          declaration.mark_eligible!
          declaration.reload
        end

        it { is_expected.to be_eligible_state }
      end

      context "when delivery_partner is blank but secondary_delivery_partner is not" do
        before do
          declaration.delivery_partner = nil
          declaration.secondary_delivery_partner = delivery_partner
          declaration.valid?
        end

        it { expect(declaration.errors).to include :secondary_delivery_partner_id }
      end

      context "when delivery_partner and secondary_delivery_partner are the same" do
        before do
          declaration.secondary_delivery_partner = delivery_partner
        end

        it "is invalid" do
          expect(declaration).to have_error(:secondary_delivery_partner_id, :duplicate_delivery_partner, "The property '#/secondary_delivery_partner_id' cannot have the same value as the property '#/delivery_partner_id'")
        end
      end
    end

    context "when the declaration_date is in the future" do
      before { subject.declaration_date = 1.day.from_now }

      it "has an error on create" do
        expect(subject.save).to be_falsey
        expect(subject).to have_error(:declaration_date, :future_declaration_date, "The '#/declaration_date' value cannot be a future date. Check the date and try again.")
      end

      it "has an error on update" do
        subject.declaration_date = 10.months.from_now
        expect(subject.save).to be_falsey
        expect(subject).to have_error(:declaration_date, :future_declaration_date, "The '#/declaration_date' value cannot be a future date. Check the date and try again.")
      end
    end

    context "when declaration_date is before the acceptance window start" do
      context "when declaration is being created" do
        before do
          subject.application.update!(training_starts_at: 2.months.ago.to_date)
          subject.milestone.update!(acceptance_window_start_offset: 1, acceptance_window_end_offset: 2)
          subject.declaration_date = subject.milestone.acceptance_window_start_date_for(training_starts_at: subject.application.training_starts_at) - 1.week
        end

        it "has a meaningful error" do
          expect(subject).to be_invalid
          expect(subject).to have_error(:declaration_date, :declaration_before_schedule_start, "Enter a '#/declaration_date' that's on or after the schedule start.")
        end
      end

      context "when declaration already exists" do
        let(:teacher) { create(:teacher) }
        let(:course) { create(:course) }

        let(:application) { create(:application, :accepted, teacher:, course:) }

        subject { build(:declaration, course:, teacher:, application:, delivery_partner: nil).tap { |d| d.save!(validate: false) } }

        context "when declaration_date is not changed" do
          it { is_expected.to be_valid }
        end

        context "when declaration_date is going to be changed" do
          it "is not valid" do
            subject.application.update!(training_starts_at: 2.months.ago.to_date)
            subject.milestone.update!(acceptance_window_start_offset: 1, acceptance_window_end_offset: 2)
            subject.declaration_date = subject.milestone.acceptance_window_start_date_for(training_starts_at: subject.application.training_starts_at) - 1.week

            expect(subject).not_to be_valid
          end
        end
      end
    end

    context "when declaration_date is at the acceptance window start" do
      before do
        subject.application.update!(training_starts_at: 2.months.ago.to_date)
        subject.milestone.update!(acceptance_window_start_offset: 1, acceptance_window_end_offset: 2)
        subject.declaration_date = subject.milestone.acceptance_window_start_date_for(training_starts_at: subject.application.training_starts_at)
      end

      it { is_expected.to be_valid }
    end

    context "when declaration_date is after the acceptance window end" do
      before do
        subject.application.update!(training_starts_at: 2.months.ago.to_date)
        subject.milestone.update!(acceptance_window_start_offset: 0, acceptance_window_end_offset: 1)
        subject.declaration_date = subject.milestone.acceptance_window_end_date_for(training_starts_at: subject.application.training_starts_at) + 1.day
      end

      it "has a meaningful error" do
        expect(subject).to be_invalid
        expect(subject).to have_error(:declaration_date, :declaration_after_schedule_end, "Enter a '#/declaration_date' that's on or before the schedule end.")
      end
    end

    context "when declaration_date is at the acceptance window end" do
      before do
        subject.application.update!(training_starts_at: 2.months.ago.to_date)
        subject.milestone.update!(acceptance_window_start_offset: 0, acceptance_window_end_offset: 1)
        subject.declaration_date = subject.milestone.acceptance_window_end_date_for(training_starts_at: subject.application.training_starts_at)
      end

      it { is_expected.to be_valid }
    end

    context "when milestone has no acceptance_window_end_date" do
      before do
        subject.application.update!(training_starts_at: 1.month.ago.to_date)
        subject.milestone.update!(acceptance_window_start_offset: 0, acceptance_window_end_offset: nil)
        subject.declaration_date = subject.milestone.acceptance_window_start_date_for(training_starts_at: subject.application.training_starts_at) + 1.day
      end

      it { is_expected.to be_valid }
    end
  end

  describe "delegations" do
    it { is_expected.to delegate_method(:course).to(:application) }
    it { is_expected.to delegate_method(:teacher).to(:application) }
    it { is_expected.to delegate_method(:identifier).to(:course).with_prefix(true) }
    it { is_expected.to delegate_method(:name).to(:lead_provider).with_prefix(true) }
  end

  describe "enums" do
    it {
      expect(subject).to define_enum_for(:state).with_values(
        submitted: "submitted",
        eligible: "eligible",
        payable: "payable",
        paid: "paid",
        voided: "voided",
        ineligible: "ineligible",
      ).backed_by_column_of_type(:enum).with_suffix
    }

    it {
      expect(subject).to define_enum_for(:declaration_type).with_values(
        started: "started",
        "retained-1": "retained-1",
        "retained-2": "retained-2",
        completed: "completed",
      ).backed_by_column_of_type(:enum).with_suffix
    }

    it {
      expect(subject).to define_enum_for(:state_reason).with_values(
        duplicate: "duplicate",
      ).backed_by_column_of_type(:enum).with_suffix
    }
  end

  describe "state transition" do
    let(:declaration) { create(:declaration, application:, delivery_partner: nil, state:) }

    describe ".mark_eligible" do
      let(:state) { :submitted }

      it { expect { declaration.mark_eligible }.to change(declaration, :state).from("submitted").to("eligible") }

      context "when not submitted" do
        let(:state) { :paid }

        it { expect { declaration.mark_eligible! }.to raise_error(StateMachines::InvalidTransition) }
      end
    end

    describe ".mark_payable" do
      let(:state) { :eligible }

      it { expect { declaration.mark_payable }.to change(declaration, :state).from("eligible").to("payable") }

      context "when not eligible" do
        let(:state) { :paid }

        it { expect { declaration.mark_payable! }.to raise_error(StateMachines::InvalidTransition) }
      end
    end

    describe ".mark_paid" do
      let(:state) { :payable }

      it { expect { declaration.mark_paid }.to change(declaration, :state).from("payable").to("paid") }

      context "when not payable" do
        let(:state) { :paid }

        it { expect { declaration.mark_payable! }.to raise_error(StateMachines::InvalidTransition) }
      end
    end

    describe ".mark_ineligible" do
      context "when submitted" do
        let(:state) { :submitted }

        it { expect { declaration.mark_ineligible }.to change(declaration, :state).from("submitted").to("ineligible") }
      end

      context "when not submitted/eligible/payable/paid" do
        let(:state) { :voided }

        it { expect { declaration.mark_ineligible! }.to raise_error(StateMachines::InvalidTransition) }
      end
    end

    describe ".mark_voided" do
      context "when submitted" do
        let(:state) { :submitted }

        it { expect { declaration.mark_voided }.to change(declaration, :state).from("submitted").to("voided") }
      end

      context "when eligible" do
        let(:state) { :eligible }

        it { expect { declaration.mark_voided }.to change(declaration, :state).from("eligible").to("voided") }
      end

      context "when payable" do
        let(:state) { :payable }

        it { expect { declaration.mark_voided }.to change(declaration, :state).from("payable").to("voided") }
      end

      context "when ineligible" do
        let(:state) { :ineligible }

        it { expect { declaration.mark_voided }.to change(declaration, :state).from("ineligible").to("voided") }
      end

      context "when the declaration has a value" do
        let(:state) { :eligible }

        before { declaration.assign_attributes(contract_value: 400, uplift_value: 40, value: 440) }

        it "sets the value and its parts to 0" do
          declaration.mark_voided

          expect(declaration).to have_attributes(contract_value: 0, uplift_value: 0, value: 0)
        end
      end

      context "when not submitted/eligible/payable/ineligible" do
        let(:state) { :paid }

        it { expect { declaration.mark_voided! }.to raise_error(StateMachines::InvalidTransition) }
      end
    end

    describe ".revert_to_eligible" do
      let(:state) { :payable }

      it { expect { declaration.revert_to_eligible }.to change(declaration, :state).from("payable").to("eligible") }

      context "when not payable" do
        let(:state) { :paid }

        it { expect { declaration.revert_to_eligible! }.to raise_error(StateMachines::InvalidTransition) }
      end

      context "when submitted" do
        let(:state) { :submitted } # valid transition, but wrong event name

        it { expect { declaration.revert_to_eligible! }.to raise_error(StateMachines::InvalidTransition) }
      end
    end
  end

  describe "#clawback!" do
    subject(:paid_declaration) { create(:declaration, :paid, application:, delivery_partner: nil) }

    before { paid_declaration.clawback! }

    it { expect(paid_declaration.clawback_declaration).to be_present }
    it { expect(paid_declaration.clawback_declaration.state).to eq("awaiting_clawback") }
    it { expect(paid_declaration.state).to eq("paid") }
    it { expect(paid_declaration.clawback_declaration.paid_declaration).to eq(paid_declaration) }

    context "when the paid declaration has a value" do
      subject(:paid_declaration) do
        create(:declaration, :paid, application:, delivery_partner: nil, contract_value: 400, uplift_value: 40, value: 440)
      end

      it "claws back the value and its parts" do
        expect(paid_declaration.clawback_declaration).to have_attributes(contract_value: -400, uplift_value: -40, value: -440)
      end
    end
  end

  describe "#uplift_paid?" do
    let(:declaration_type) { :started }
    let(:state) { described_class::UPLIFT_PAID_STATES.sample }

    subject(:declaration) do
      build(:declaration, application:, delivery_partner: nil, declaration_type:, state:)
    end

    it { is_expected.to be_uplift_paid }

    described_class.declaration_types.keys.excluding("started").each do |ineligible_declaration_type|
      context "when declaration_type is #{ineligible_declaration_type}" do
        let(:declaration_type) { ineligible_declaration_type }

        it { is_expected.not_to be_uplift_paid }
      end
    end

    described_class::UPLIFT_PAID_STATES.each do |eligible_state|
      context "when state is #{eligible_state}" do
        let(:state) { eligible_state }

        it { is_expected.to be_uplift_paid }
      end
    end

    described_class.states.keys.excluding(described_class::UPLIFT_PAID_STATES).each do |ineligible_state|
      context "when state is #{ineligible_state}" do
        let(:state) { ineligible_state }

        it { is_expected.not_to be_uplift_paid }
      end
    end
  end

  describe "#ineligible_for_funding_reason" do
    let(:state) { :ineligible }
    let(:state_reason) { nil }
    let(:declaration) { build(:declaration, application:, delivery_partner: nil, state:, state_reason:) }

    subject { declaration.ineligible_for_funding_reason }

    it { is_expected.to be_nil }

    context "when the state_reason is 'duplicate'" do
      let(:state_reason) { "duplicate" }

      it { is_expected.to eq("duplicate_declaration") }
    end

    described_class.states.keys.excluding("ineligible").each do |ineligible_state|
      context "when the state is #{ineligible_state}" do
        let(:state) { ineligible_state }

        it { is_expected.to be_nil }
      end
    end
  end

  describe "#eligible_for_payment?" do
    subject { build(:declaration, application:, delivery_partner: nil, state:) }

    context "when the state is payable" do
      let(:state) { :payable }

      it { is_expected.to be_eligible_for_payment }
    end

    context "when the state is eligible" do
      let(:state) { :eligible }

      it { is_expected.to be_eligible_for_payment }
    end

    described_class.states.keys.excluding("payable", "eligible").each do |eligible_state|
      context "when the state is #{eligible_state}" do
        let(:state) { eligible_state }

        it { is_expected.not_to be_eligible_for_payment }
      end
    end
  end

  describe "scopes" do
    describe ".latest_first" do
      let!(:latest_declaration) { create(:declaration, application:, delivery_partner: nil) }
      let!(:older_declaration) { travel_to(1.day.ago) { create(:declaration, application: create(:application, :accepted, course_cohort:), delivery_partner: nil) } }

      it "returns the declarations with those created latest first" do
        expect(described_class.latest_first).to eq([latest_declaration, older_declaration])
      end
    end

    describe ".eligible_for_outcomes" do
      subject { described_class.eligible_for_outcomes(lead_provider, course_identifier) }

      let(:lead_provider) { create(:lead_provider) }
      let(:course) { Course.first || create(:course) }
      let(:course_identifier) { course.identifier }
      let(:cohort_not_requiring_delivery_partner) { create(:cohort, registration_starts_at: Date.new(2023, 4, 1)) }
      let(:completed_declaration) do
        create(:declaration,
               :completed,
               :payable,
               application: create(:application, :accepted, course_cohort: create(:course_cohort, course:, registration_period: cohort_not_requiring_delivery_partner), lead_provider:),
               lead_provider:,
               delivery_partner: nil)
      end
      let(:older_completed_declaration) do
        travel_to(1.hour.ago) do
          create(:declaration,
                 :completed,
                 :payable,
                 application: create(:application, :accepted, course_cohort: create(:course_cohort, course:, registration_period: cohort_not_requiring_delivery_partner), lead_provider:),
                 lead_provider:,
                 delivery_partner: nil)
        end
      end

      before do
        # Not a completed declaration.
        create(:declaration,
               :payable,
               application: create(:application, :accepted, course_cohort: create(:course_cohort, course:, registration_period: cohort_not_requiring_delivery_partner), lead_provider:),
               lead_provider:,
               delivery_partner: nil,
               declaration_type: "retained-1")

        # Declaration on another provider.
        other_lead_provider = create(:lead_provider)
        create(:declaration,
               :completed,
               :payable,
               application: create(:application, :accepted, course_cohort: create(:course_cohort, course:, registration_period: cohort_not_requiring_delivery_partner), lead_provider: other_lead_provider),
               lead_provider: other_lead_provider,
               delivery_partner: nil)

        # Declaration with different course.
        other_course = create(:course, identifier: "other-course")
        create(:declaration,
               :completed,
               :payable,
               application: create(:application, :accepted, course_cohort: create(:course_cohort, course: other_course, registration_period: cohort_not_requiring_delivery_partner), lead_provider:),
               lead_provider:,
               delivery_partner: nil)

        # Declarations that are not billable or voidable.
        Declaration.states.keys.excluding(Declaration::BILLABLE_STATES + Declaration::VOIDABLE_STATES).each do |state|
          create(:declaration,
                 :completed,
                 application: create(:application, :accepted, course_cohort: create(:course_cohort, course:, registration_period: cohort_not_requiring_delivery_partner), lead_provider:),
                 lead_provider:,
                 delivery_partner: nil,
                 state:)
        end
      end

      it { is_expected.to eq([completed_declaration, older_completed_declaration]) }

      context "when there are no declarations" do
        before { Declaration.destroy_all }

        it { is_expected.to be_empty }
      end
    end

    describe "declaration states" do
      let(:cohort_not_requiring_delivery_partner) { create(:cohort, registration_starts_at: Date.new(2023, 4, 1)) }

      let(:declarations) do
        described_class.states.keys.map do |state|
          application = create(:application, course_cohort: create(:course_cohort, registration_period: cohort_not_requiring_delivery_partner))

          create(:declaration, application:, state:, delivery_partner: nil)
        end
      end
      let(:voided_paid_declaration) { create(:declaration, :voided_paid) }

      describe ".billable" do
        it "returns declarations with billable states" do
          billable_declarations = declarations.select { |d| %w[eligible payable paid].include?(d.state) && d.clawback_declaration.nil? }

          expect(described_class.billable).to match_array(billable_declarations)
        end
      end

      describe ".voidable" do
        it "returns declarations with voidable states" do
          voidable_declarations = declarations.select { |d| %w[submitted eligible payable ineligible].include?(d.state) }

          expect(described_class.voidable).to match_array(voidable_declarations)
        end
      end

      describe ".changeable" do
        it "returns declarations with changeable states" do
          changeable_declarations = declarations.select { |d| %w[eligible submitted].include?(d.state) }

          expect(described_class.changeable).to match_array(changeable_declarations)
        end
      end

      describe ".billable_or_changeable" do
        it "returns declarations with either billable or changeable states" do
          states = %w[submitted eligible payable paid]
          billable_or_changeable = declarations.select { |d| states.include?(d.state) }

          expect(described_class.billable_or_changeable).to match_array(billable_or_changeable)
        end
      end

      describe ".billable_or_voidable" do
        it "returns declarations with either billable or voidable states" do
          states = %w[submitted eligible payable paid ineligible]
          billable_or_voidable = declarations.select { |d| states.include?(d.state) }

          expect(described_class.billable_or_voidable).to match_array(billable_or_voidable)
        end
      end

      describe ".awaiting_clawback" do
        it "returns declarations which are in the awaiting_clawback state" do
          expect(described_class.awaiting_clawback.pluck(:state)).to all eq("awaiting_clawback")
        end
      end
    end

    describe ".with_lead_provider" do
      let(:lead_provider) { declaration.lead_provider }
      let(:declaration) { create(:declaration, application:, delivery_partner: nil) }

      before do
        other_lead_provider = create(:lead_provider)
        create(:declaration,
               application: create(:application, :accepted, course_cohort:, lead_provider: other_lead_provider),
               lead_provider: other_lead_provider,
               delivery_partner: nil)
      end

      it { expect(described_class.with_lead_provider(lead_provider)).to contain_exactly(declaration) }
    end

    describe ".completed" do
      let(:completed_declaration) { create(:declaration, :completed, application:, delivery_partner: nil) }

      it { expect(described_class.completed).to contain_exactly(completed_declaration) }
    end

    describe ".with_course_identifier" do
      let(:cohort_not_requiring_delivery_partner) { create(:cohort, registration_starts_at: Date.new(2023, 4, 1)) }
      let(:course) { Course.first || create(:course) }
      let(:course_identifier) { course.identifier }
      let(:declaration) do
        create(:declaration,
               application: create(:application, course_cohort: create(:course_cohort, course:, registration_period: cohort_not_requiring_delivery_partner)),
               delivery_partner: nil)
      end

      before do
        Course::IDENTIFIERS.excluding(course_identifier).each do |identifier|
          course = Course.find_by(identifier:)
          next unless course

          create(:declaration,
                 application: create(:application, course_cohort: create(:course_cohort, course:, registration_period: cohort_not_requiring_delivery_partner)),
                 delivery_partner: nil)
        end
      end

      it { expect(described_class.with_course_identifier(course_identifier)).to contain_exactly(declaration) }
    end

    describe ".for_delivery_partners" do
      subject { Declaration.for_delivery_partners(delivery_partner) }

      let(:course_cohort) { create(:course_cohort) }
      let(:declaration_as_primary) do
        create :declaration, lead_provider:, application:, delivery_partner:, milestone:
      end
      let(:milestone) do
        course_cohort.course.milestones.find_or_create_by!(declaration_type: Milestone::STARTED) do |record|
          record.acceptance_window_start_offset = 0
          record.acceptance_window_end_offset = 1
        end
      end
      let(:application) { create(:application, :accepted, course_cohort:, lead_provider:) }
      let(:lead_provider) { create(:lead_provider) }

      let(:delivery_partner) do
        create(:delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}", lead_providers: { course_cohort => lead_provider })
      end
      let(:secondary_delivery_partner) do
        create(:delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}", lead_providers: { course_cohort => lead_provider })
      end

      before { course_cohort.course_cohort_providers.find_or_create_by!(lead_provider:) }

      it { is_expected.to include declaration_as_primary }

      context "when declared as secondary partner" do
        subject { Declaration.for_delivery_partners(secondary_delivery_partner) }

        let :declaration_as_secondary do
          create :declaration, lead_provider:,
                               application:,
                               milestone:,
                               delivery_partner:,
                               secondary_delivery_partner:
        end

        it { is_expected.to include declaration_as_secondary }
      end
    end
  end

  describe "paper_trail" do
    it "enables paper trail" do
      expect(Declaration.new).to be_versioned
    end
  end

  describe "#available_delivery_partner_ids" do
    subject(:available_delivery_partner_ids) { declaration.available_delivery_partner_ids }

    let :lead_provider do
      create :lead_provider, delivery_partners: {
        course_cohort => twenty_three_partner,
        create(:course_cohort, course: create(:course), registration_period: create(:cohort, registration_starts_at: Date.new(2024, 4, 1))) => twenty_four_partner,
      }
    end

    let(:twenty_three) { create(:cohort, registration_starts_at: Date.new(2023, 4, 1)) }
    let(:course_cohort) { create(:course_cohort, registration_period: twenty_three) }
    let(:milestone) do
      course_cohort.course.milestones.find_or_create_by!(declaration_type: Milestone::STARTED) do |record|
        record.acceptance_window_start_offset = 0
        record.acceptance_window_end_offset = 1
      end
    end
    let(:application) { create(:application, :accepted, course_cohort:, lead_provider:) }
    let(:declaration) { build(:declaration, application:, lead_provider:, milestone:, delivery_partner: nil) }
    let(:twenty_three_partner) { create(:delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}") }
    let(:twenty_four_partner) { create(:delivery_partner, name: "Delivery Partner #{SecureRandom.uuid}") }

    before { create(:course_cohort_provider, course_cohort:, lead_provider:) }

    it { is_expected.to include twenty_three_partner.id }
    it { is_expected.not_to include twenty_four_partner.id }

    context "without delivery_partner" do
      let(:lead_provider) { create(:lead_provider, delivery_partners: {}) }
      # we need to override the delivery_partner as the factory create one and associates it with the lead_provider
      let(:declaration) { build(:declaration, lead_provider:, milestone:, delivery_partner: nil) }

      it { is_expected.to be_empty }
    end

    context "without milestone" do
      before { allow(lead_provider).to receive(:delivery_partners_for_course_cohort) }

      let(:declaration) { build(:declaration, delivery_partner: nil, lead_provider:, milestone: nil, declaration_date: 1.day.ago) }

      it { is_expected.to be_empty }

      it "avoids querying the database" do
        available_delivery_partner_ids

        expect(lead_provider).not_to have_received(:delivery_partners_for_course_cohort)
      end
    end
  end

  describe "#state_history", :versioning do
    subject { declaration.state_history }

    context "with default initial state" do
      let(:declaration) { create(:declaration, application:, delivery_partner: nil) }

      it { is_expected.to eq [["submitted", declaration.created_at]] }

      context "and changes" do
        let(:new_state_at) { 1.hour.ago.beginning_of_minute }

        before do
          travel_to(1.day.ago)    { declaration.update! ecf_id: SecureRandom.uuid } # changing anything other than state is ignored
          travel_to(new_state_at) { declaration.mark_eligible! }
        end

        it { is_expected.to eq [["submitted", declaration.created_at], ["eligible", new_state_at]] }
      end
    end

    context "with specific initial state" do
      let(:declaration) { create(:declaration, :payable, application:, delivery_partner: nil) }

      it { is_expected.to eq [["payable", declaration.created_at]] }

      context "and changes" do
        let(:new_state_at) { 1.hour.ago.beginning_of_minute }

        before do
          travel_to(1.day.ago)    { declaration.update! ecf_id: SecureRandom.uuid } # changing anything other than state is ignored
          travel_to(new_state_at) { declaration.mark_paid! }
        end

        it { is_expected.to eq [["payable", declaration.created_at], ["paid", new_state_at]] }
      end
    end
  end
end
