require "rails_helper"

RSpec.describe RequestTrnJob, type: :job do
  describe "#perform" do
    let(:trn_request) { create(:trn_request, refresh_token: "old-token", refresh_token_updated_at: 1.day.ago) }
    let(:teacher) { trn_request.teacher }
    let(:refresh_service) { instance_double(TeacherAuth::RefreshToken) }
    let(:activate_service) { instance_double(TeacherAuth::ActivateTrn) }

    def stub_trn_services(trn: nil, refresh_fails: false)
      allow(TeacherAuth::RefreshToken).to receive(:new).and_return(refresh_service)
      allow(refresh_service).to receive(:call).and_return(
        refresh_fails ? nil : { access_token: "new-access-token", refresh_token: "new-refresh-token" },
      )
      allow(TeacherAuth::ActivateTrn).to receive(:new).and_return(activate_service)
      allow(activate_service).to receive(:call).and_return(trn ? { trn: trn } : nil)
    end

    context "when TRN is returned immediately" do
      before { stub_trn_services(trn: "1234567") }

      it "updates teacher with TRN, completes the request, and clears the refresh token" do
        freeze_time do
          described_class.perform_now(trn_request)

          expect(teacher.reload.trn).to eq("1234567")
          expect(trn_request.reload).to have_attributes(
            activation_requested_at: Time.current,
            completed_at: Time.current,
            refresh_token: nil,
            refresh_token_updated_at: nil,
          )
        end
      end

      it "accepts a Teacher argument for already-queued jobs" do
        described_class.perform_now(teacher)

        expect(teacher.reload.trn).to eq("1234567")
        expect(trn_request.reload).to be_completed
      end

      shared_examples "a failed TRN resolution" do |message|
        before { allow(Sentry).to receive(:capture_message) }

        it "leaves the teacher unchanged and clears the refresh token to stop polling" do
          freeze_time do
            described_class.perform_now(trn_request)

            expect(trn_request.reload).to have_attributes(
              completed_at: nil,
              refresh_token: nil,
              refresh_token_updated_at: nil,
              activation_requested_at: Time.current,
            )
            expect(TrnRequest.needing_activation_check).not_to include(trn_request)
          end
        end

        it "reports to Sentry" do
          described_class.perform_now(trn_request)

          expect(Sentry).to have_received(:capture_message).with(
            "[RequestTrnJob] #{message}",
            level: :error,
            extra: { trn_request_id: trn_request.id, teacher_id: teacher.id },
          )
        end
      end

      context "when another active teacher already holds the TRN without a course and cohort clash" do
        let!(:existing_teacher) { create(:teacher, trn: "1234567") }
        let!(:waiting_application) { create(:application, teacher:) }

        before { allow(Sentry).to receive(:capture_message) }

        it "merges the waiting teacher into the existing teacher without alerting Sentry" do
          described_class.perform_now(trn_request)

          expect(Teacher).not_to exist(teacher.id)
          expect(TrnRequest).not_to exist(trn_request.id)
          expect(waiting_application.reload.teacher).to eq(existing_teacher)
          expect(Sentry).not_to have_received(:capture_message)
        end
      end

      context "when another active teacher holds the TRN with a course and cohort clash" do
        let(:course_cohort) { create(:course_cohort) }
        let!(:existing_teacher) { create(:teacher, trn: "1234567") }

        before do
          create(:application, :accepted, teacher: existing_teacher, course_cohort:)
          create(:application, :pending, teacher:, course_cohort:)
        end

        it_behaves_like "a failed TRN resolution", "Both teachers have an application for the same course and cohort"
      end

      context "when the teacher gets a different TRN while activation is in flight" do
        before do
          allow(activate_service).to receive(:call) do
            teacher.update!(trn: "9999999")
            { trn: "1234567" }
          end
        end

        it_behaves_like "a failed TRN resolution", "Teacher already has a different TRN"

        it "does not overwrite the teacher's existing TRN" do
          described_class.perform_now(trn_request)
          expect(teacher.reload.trn).to eq("9999999")
        end
      end

      context "when the TRN request is destroyed while activation is in flight" do
        before do
          allow(activate_service).to receive(:call) do
            trn_request.destroy!
            { trn: "1234567" }
          end
        end

        it "exits cleanly without raising" do
          expect { described_class.perform_now(trn_request) }.not_to raise_error
        end
      end
    end

    context "when TRN is pending" do
      before { stub_trn_services(trn: nil) }

      it "updates refresh token and sets activation_requested_at" do
        freeze_time do
          described_class.perform_now(trn_request)

          expect(teacher.reload.trn).to be_nil
          expect(trn_request.reload).to have_attributes(
            refresh_token: "new-refresh-token",
            refresh_token_updated_at: Time.current,
            activation_requested_at: Time.current,
            completed_at: nil,
          )
        end
      end

      context "when the TRN request is destroyed while activation is in flight" do
        before do
          allow(activate_service).to receive(:call) do
            trn_request.destroy!
            nil
          end
        end

        it "exits cleanly without raising" do
          expect { described_class.perform_now(trn_request) }.not_to raise_error
        end
      end
    end

    context "when the TRN request is already completed" do
      let(:trn_request) { create(:trn_request, :completed, refresh_token: "token") }

      it "does not call refresh service" do
        expect(TeacherAuth::RefreshToken).not_to receive(:new)
        described_class.perform_now(trn_request)
      end
    end

    context "when the TRN request has no refresh_token" do
      let(:trn_request) { create(:trn_request, :without_refresh_token) }

      it "does not call refresh service" do
        expect(TeacherAuth::RefreshToken).not_to receive(:new)
        described_class.perform_now(trn_request)
      end
    end

    context "when activation was already requested" do
      let(:requested_at) { 1.hour.ago.change(usec: 0) }
      let(:trn_request) { create(:trn_request, refresh_token: "token", activation_requested_at: requested_at) }

      before { stub_trn_services(trn: "1234567") }

      it "checks again, updates TRN, completes the request, and keeps original activation_requested_at" do
        freeze_time do
          described_class.perform_now(trn_request)

          expect(teacher.reload.trn).to eq("1234567")
          expect(trn_request.reload).to have_attributes(
            activation_requested_at: requested_at,
            completed_at: Time.current,
            refresh_token: nil,
            refresh_token_updated_at: nil,
          )
        end
      end
    end

    context "when refresh token fails" do
      before { stub_trn_services(refresh_fails: true) }

      it "raises RefreshTokenError" do
        expect { described_class.new.perform(trn_request) }.to raise_error(RequestTrnJob::RefreshTokenError)
        expect(trn_request.reload.activation_requested_at).to be_nil
      end
    end

    context "when the token is invalid" do
      before do
        allow(TeacherAuth::RefreshToken).to receive(:new).and_return(refresh_service)
        allow(refresh_service).to receive(:call).and_return(:invalid_token)
      end

      it "clears the TrnRequest's auth tokens" do
        described_class.perform_now(trn_request)
        expect(trn_request.reload).to have_attributes(refresh_token: nil, refresh_token_updated_at: nil)
      end

      it "does not raise an error" do
        expect { described_class.perform_now(trn_request) }.not_to raise_error
      end
    end

    context "when activate TRN returns nil" do
      before { stub_trn_services(trn: nil) }

      it "updates refresh token without setting TRN" do
        freeze_time do
          described_class.perform_now(trn_request)

          expect(teacher.reload.trn).to be_nil
          expect(trn_request.reload).to have_attributes(
            refresh_token: "new-refresh-token",
            activation_requested_at: Time.current,
            completed_at: nil,
          )
        end
      end
    end

    context "when the queued TrnRequest is destroyed before the job runs" do
      let(:serialized_job) { described_class.new(trn_request).serialize }

      before do
        serialized_job
        trn_request.destroy!
        allow(Sentry).to receive(:capture_exception)
      end

      it "discards the job without reporting to Sentry" do
        expect { ActiveJob::Base.execute(serialized_job) }.not_to raise_error
        expect(Sentry).not_to have_received(:capture_exception)
      end
    end
  end
end
