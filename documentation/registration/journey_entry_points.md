# Registration journey entry points

Registration journey URLs are handled by `RegistrationsController`. The
controller maps the first URL segment (`journey_slug`) to a wizard class in
`WIZARD_COURSE_MAP`, then uses the second segment (`step_slug`) as the current
DfE Wizard step. For example, `/registrations/reception/course-start-date`
loads the `:course_start_date` step in
`Registrations::Journeys::ExcellenceInReceptionWizard`.

The route declarations are in `config/routes.rb`; the wizard map and shared
entry checks are in `app/controllers/registrations_controller.rb`.

## Current entry points

| Entry URL | Wizard | Availability | What it does |
| --- | --- | --- | --- |
| `/registrations/reception` | `Registrations::Journeys::ExcellenceInReceptionWizard` | All environments | Starts the reception registration journey. The wizard uses the reception course and has its own funding and workplace branches. |
| `/registrations/course-selection` | `Registrations::Journeys::CourseSelectionWizard` | Development, test and review | Starts with a self-funded choice, then displays available courses grouped into SEND and early years. Choosing a course redirects to the journey URL for that course identifier. |
| `/registrations/tte-early-years` | `Registrations::Journeys::CommonCourseWizard` | Development, test and review | Runs the shared course journey for the early-years course. |
| `/registrations/npd-send-eip` | `Registrations::Journeys::CommonCourseWizard` | Development, test and review | Runs the shared course journey for SEND inclusive practice for teachers. |
| `/registrations/npd-send-eipl` | `Registrations::Journeys::CommonCourseWizard` | Development, test and review | Runs the shared course journey for SEND inclusive practice for leaders. |

Append a step slug to view a particular step, for example
`/registrations/reception/choose-school`. The root URL without a step redirects
to that wizard's root step. On entry, the wizard clears answers from previous
attempts, except for state explicitly preserved by that wizard. The controller
also applies registration-closed, course-cohort availability, authentication
and application eligibility checks as appropriate.

The course-specific URLs use the course identifier as their journey slug. The
controller looks up that course and injects it into `CommonCourseWizard`; the
reception journey is mapped separately to the human-friendly slug `reception`.

## How the journeys are assembled

The wizard graphs live in `app/wizards/registrations/journeys/`:

- `course_selection_wizard.rb` defines the course-selection start and grouped
  course options. Its course answers redirect to
  `/registrations/:course_journey_slug`.
- `common_course_wizard.rb` defines the course-specific check-course and
  check-answers steps, and composes
  `Shared::CommonFundingEligibilityJourneyWizard` between them. A self-funded
  applicant skips the check-course and shared eligibility section and goes
  straight to check answers.
- `excellence_in_reception_wizard.rb` defines the reception journey, including
  its conditional routes for course start date, workplace and funding. The
  check-answers step creates the application; the final
  `registration_submitted` step displays the confirmation page.

The shared funding section is defined in
`app/wizards/registrations/journeys/shared/common_funding_eligibility_journey_wizard.rb`.
It receives the host graph and the step IDs to join after and before. This keeps
the section's graph wiring with the reusable journey while each host wizard
chooses where that section belongs.

Each wizard declares DfE Wizard graph nodes, edges and conditional transitions
in its `steps_processor`. Step display and validation settings are declared
with `configure_step`; shared step implementations are under
`app/wizards/registrations/steps/shared/`, and their ERB templates are under
`app/views/registrations/shared/`.

## Legacy registration URLs

The older `/registration/:step` routes still point to
`RegistrationWizardController`. When the `new_reception_registration_journey`
feature flag is enabled, requests to those legacy journey routes redirect to
`/registrations/reception/start`. The legacy routes and the new wizard routes
are therefore separate entry points, with the flag controlling the handoff for
the old reception journey.
