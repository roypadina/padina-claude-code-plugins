# Maccabi recipes (verified live unless marked)

All commands: `M=${CLAUDE_PLUGIN_ROOT}/scripts/maccabi.mjs` (the plugin's install folder), run as `node $M <verb> <person> '<path>'`.
`{mid}` in a path is replaced by the person's member id. Date range for lists: `from_date=1900-01-01&to_date=2099-12-31`.
Lists → `jq`; never print whole responses (medical data, and they are big).

## Form 17 / התחייבות (commitment for a hospital or institute)
1. List: `node $M post <person> 'RequestsAndApprovalsAPI/v1/members/0/{mid}/requests_and_cases'`
   → bare array. Form 17 rows: `type_name == "בקשה להתחייבות"`. Fields: `status` (`אושר` = approved), `subject`,
   `obligation_provider_name`, `obligation_expiration_date`, `obligation_treatment_date`, `interaction_id`.
   Valid = `obligation_expiration_date >= today`. Other rows here: refunds, medicine pre-approvals.
2. Detail: `node $M get <person> 'RequestsAndApprovalsAPI/v1/members/0/{mid}/cases/<interaction_id>'`
   → `.extended_properties.obligation`: `obligation_number`, `service_provider`, `patient_payment`, `expires_on`,
   `treatment_date`, `print_document_uri`, `timestamp`, `hash`. `.documents[]` = files the member uploaded.
3. The Form 17 PDF itself (`טופס התחייבות`):
   `node $M pdf <person> 'RequestsAndApprovalsAPI/v1/members/0/{mid}/service_requests_document?doc_uri=<print_document_uri>&timestamp=<timestamp>&hash=<hash>' <out.pdf>`
   (doc_uri as given, not re-encoded).

## Medical approvals and consultant answers (אישור רפואי, תשובת יועץ)
- List: `get 'MedicalFileAPI/v1/members/0/{mid}/approvals?from_date=1900-01-01&to_date=2099-12-31'` → `.approval[]`
  (`title_name`, `practitioner_full_name`, `specialization_description`, `approval_date`, `pdf_link`, `timestamp`, `hash`).
- PDF: `pdf 'MedicalFileAPI/v1/members/0/{mid}/pdf?path=<pdf_link>&timestamp=<timestamp>&hash=<hash>' <out.pdf>` (pdf_link verbatim, already encoded).

## Referrals (הפניות) to tests / specialists
- List: `get 'MedicalFileAPI/v1/members/0/{mid}/referrals?from_date=1900-01-01&to_date=2099-12-31'` → `.referrals[]`
  (`title_name`, `displaying_name`, `referral_date`, `referral_date_to`, `service_provider_full_name`,
  `service_provider_specialization_Description`, `pdf_link`, `timestamp`, `hash`). Valid = `referral_date_to >= today`.
- PDF: same route as approvals: `pdf 'MedicalFileAPI/v1/members/0/{mid}/pdf?path=<pdf_link>&timestamp=<timestamp>&hash=<hash>' <out.pdf>`.
- Pending (asked for, not yet used): `get 'RequestsAndApprovalsAPI/v1/members/0/{mid}/pending/referrals'` → `.pending_referrals[]` (`referral_number`, `type_referral`, `treatments[]`).

## Doctor visit summaries (סיכום ביקור)
1. Visits (last 12 months only): `post 'AppointmentOrderAPI/v1/members/0/{mid}/visits/history'` → `.results[]`
   (`appointment_id`, `appointment_date`, `service_provider_name`, `service_name`, `has_summery_file` [sic]).
2. Detail: `get 'AppointmentOrderAPI/v1/members/0/{mid}/visits/<appointment_id>'` (204 = no summary) →
   `diagnosis`, `visit_recommendations`, `referrals[]`, `drugs[]`, `approvals[]`, `visit_summary_pdf_link`, `timestamp`, `hash`.
3. PDF: `pdf 'AppointmentOrderAPI/v1/members/0/{mid}/pdf?path=<encodeURIComponent(visit_summary_pdf_link)>&timestamp=<timestamp>&hash=<hash>' <out.pdf>`
   (here the link MUST be URL-encoded: `jq -r '@uri'`).

## Medications written by doctors (מרשמים)
- List: `post 'MedicalFileAPI/v1/members/0/{mid}/prescriptions'` → `.results[]` (`drug_name`, `drug_instructions`,
  `prescriber_name`, `specialization`, `from_date`, `to_date`, `is_active`, `day_remain`, `is_permanent_drug`,
  `is_prescription_renewal`, `purchase_status`, `dispensed_date`, `file_link`, `doc_id`, `timestamp`, `hash`).
  Current = `to_date >= today` (`is_active` and `day_remain` are not reliable). `purchase_status` is an unmapped code — don't guess.
- PDF: `pdf 'MedicalFileAPI/v1/members/0/{mid}/getprescriptionpdf?timestamp=<timestamp>&hash=<hash>&data=<doc_id>&path=<encodeURIComponent(file_link)>' <out.pdf>`.

## Lab and test results (תוצאות בדיקות) — TestResultsAPI, verified live
Gender in bodies: `"ז"` male / `"נ"` female (`logged_user_gender` = the signed-in holder, `current_user_gender` = the member read).
- List: `post <p> 'TestResultsAPI/v1/members/0/{mid}/tests' '{"members":[],"categories":[],"logged_user_gender":"<ז|נ>","current_user_gender":"<ז|נ>"}'` → `{categories[], tests[]}`; a test: `request_id`, `doc_id`, `execute_date`, `result_date`, `category_name` (מעבדה, U.S, רנטגן…), `procedures[].test_name`, `referrer_name`, `executing_institute`, `is_read`, `result_files[]`, `hash`, `time_stamp`. A new result = a row with today's `execute_date` / a newer `result_date`. `is_partial: true` = more values still to come. **`doc_id` contains the member's ID number** (keep it in a shell variable when passing it to `getresultsbyid`) (`2::lab_result::<request>::<ID>::0`): never print it; mask 7+ digit runs in all output.
- Values (labs): `post <p> 'TestResultsAPI/v1/members/0/{mid}/getresultsbyid' '{"request_id":…,"doc_id":…,"logged_user_gender":"<ז|נ>","current_user_gender":"<ז|נ>"}'` → `{execute_date, referrer_name, results[]: {group_name, group_values[]: {test_id, test_desc, result, units, min_lim, max_lim, message, lab_date, numeric_percentage}}}`. Out of range = `result` outside `min_lim`–`max_lim` (or a `message`).
- PDF: `pdf <p> 'TestResultsAPI/v1/members/0/{mid}/getresultsbyid/report?request_id=<id>&t=<time_stamp>&hash=<hash>&irregular_only=false&is_attachment=false&is_partial=false&date=<execute_date>' <out.pdf>` (site code; unverified). Don't Read it whole (header has ID/phone).
- Latest labs: `get <p> 'TestResultsAPI/v1/members/0/{mid}/getlatestlabresults'`. One test over time: `get <p> 'TestResultsAPI/v1/compare/0/{mid}/compare?test_id=<test_id>&date_of_result=<date>'` (site code; unverified).
- Not enabled: `followed/toggletest` (PUT, follow a test).
- The `tests` list carries doctor names, IDs and file blobs: capture it into a private scratch folder (`umask 077; W=$(mktemp -d)`, `> $W/f.json 2> $W/f.err`), print only jq-picked fields, delete the folder after. Never `> f | sed`: zsh MULTIOS copies stdout into the pipe too.
- Explaining results: values, units and the lab's own range; say which are outside it and what that usually means in plain words, and that only the doctor diagnoses. Anything far out of range → tell the user to contact the doctor today.

## Doctor / office inquiries (פניות לרופא ולמשרד)
- `get 'CommunicationWithDoctorAPI/v1/members/0/{mid}/inquiries'` → `.inquiries[]` (`request_subjects[].name`,
  `request_status`, `creation_date`, `service_provider_name`, `medical_forms_documents[]`).

## Future appointments (untested via the CLI; the site calls it)
- `post 'AppointmentOrderAPI/v2/members/0/{mid}/appointments/future'`.

## Sign-in in a browser (captured; password page reached, nothing typed)
- Start at `https://online.maccabi4u.co.il/` (redirects to `mac.maccabi4u.co.il/login?SAMLRequest…`). `/login` opened directly has no `originJWT` and shows no form.
- ID `#idNumber` (Enter submits) → `#/chooseType` (`#otpCodebySMS`, `#otpCodebyPhone`, link "כניסה עם סיסמה") → `#/loginPassword`: a second EMPTY ID field `#idNumber2` (name `citizenId`) + `#password` + `#enterWithPasswordBtn`. The ID must be typed again there.
- `#/loginPassword` also opens straight from the portal's login page; its submit is one `POST /infosec/auth {id:"0-<id>", password, type:"password"}` with `Bearer originJWT`.
- Code page: one `#otp-input` with `autocomplete="one-time-code"`.

## Family
- A child linked to a parent's Maccabi account (`{"via": "<parent>", "member_id": "<child's member id>"}` in people.json) is read with the parent's session and the child's member id in the path (no switch call). Works for referrals, PDFs, prescriptions and visits; a child's Form 17 list is unverified.
- Separate adults (own Maccabi account): own sign-in each (one session per member). `phone_suffix` picks the phone that gets the SMS when the account lists several.

## Writes — gated (`write`), each only after the user's explicit OK
Procedure for every write: build the body from the lookups below → `node $M write <person> <METHOD> '<path>' '<json>'`
prints a PREVIEW + `confirm: <code>` and sends nothing → show the user the request in plain words → only after their OK in chat:
same command + `--confirm=<code>`. A write is never retried automatically; every send is logged in `~/.config/maccabi/writes.log`.
Attachments: put `"@file:/abs/path.pdf"` as the value; the CLI inlines the file's base64 at send (the preview shows the path).

### Request a Form 17 (התחייבות) — RequestsAndApprovalsAPI, no quota
**Walked in the site (every send blocked, nothing created) — recipe below is now the site's own; first real send still unverified.** Flow: `/sonline/requestsAndApprovals/ObligationRequest/Triage/` (radio "מרפאות חוץ ומכונים (ניתוחים ואשפוזים)" = type 1) → `New` (treatment code + department) → `New/SecondPart/` (hospital, appointment date or "עדיין לא קבעתי תור", files, description ≤100, phone, "שליחת בקשה"). **Attaching the first file already creates the draft** (`POST newrequest/0/{mid}/ {"service_request_type_code":1}`), not the submit. Treatment lookup takes **digits only** (the code on the hospital summons; ≥3 digits, 2 → `service_status_code 404`; Hebrew words → 400). `service_provider` from a `providers/service_providers` row: `{service_provider_code: parseInt(String(provider_code).slice(-5)), service_provider_name: hebrew_text, service_provider_type_code: "0"+provider_type}` ("other" = 88888/""/"88"). `treatment_array[]` from a treatments row: `{treatment_code: cpt_code, treatment_name: hebrew_text, health_ministry_code: display_code, feature: attribute, as400_serial: 2-digit sequence, amount: 1}`. Submit body (site): `{service_request_type_code:1, is_draft:false, body:<text>, treatment_date:<date>|null, phone_number:<prefix+number>, member_id, member_id_code, extended_properties:{obligation_details:{service_provider, department:{clicks_code:provider_scope, service_group_code:provider_code, service_group_type:provider_type, department_description:hebrew_text}, doctor_referral?:{doctor_referral_code:referral_number, doctor_referral_name:type_referral}, treatment_array}}}` (the site's field names; check the exact casing in the PUT before the first send).
Lookups (reads, verified unless marked):
- Referral to attach as the reason: `get 'RequestsAndApprovalsAPI/v1/members/0/{mid}/pending/referrals'` → `referral_number`, `type_referral` (optional).
- Department: `get 'RequestsAndApprovalsAPI/v1/members/0/{mid}/infrastructures/codes/treatments_departments?name=<hebrew, URL-encoded>&page=1&display_result=12'` → `results[]` {`provider_scope`,`provider_code`,`provider_type`,`group_code`,`hebrew_text`}.
- Hospital / institute: `get 'RequestsAndApprovalsAPI/v1/members/0/{mid}/providers/service_providers?name=<hebrew>&page=1&display_result=12'` → `results[]` {`provider_code`,`provider_type`,`provider_scope`,`hebrew_text`}.
- Treatments: `get '…/infrastructures/codes/treatments?name=<digits of the code>&page=1&display_result=12'` → `cpt_code, hebrew_text, sequence, attribute, moh_code, maccabi_code, display_code` (verified live; e.g. `<code>` = `<name>`).
- Optional checks: `post '…/providers/preferred' '{"alternative_treatments":[…]}'`, `post '…/approval_required' '{service_provider_code,cpt_code,attribute,sequence}'`.
Writes, in order:
1. Create draft: `write <p> POST 'RequestsAndApprovalsAPI/v1/newrequest/0/{mid}/' '{"service_request_type_code":1}'` → `{uri,…}` (response shape unverified).
2. Attach (≤7 files, jpg/png/pdf; a referral or medical summary is required): `write <p> POST 'RequestsAndApprovalsAPI/v1/members/0/{mid}/<uri>' '{"base64_file":{"file":"@file:/abs/x.pdf","name":"x.pdf"}}'` → `message: "CreateDocumentSuccess"`.
3. Submit: `write <p> PUT 'RequestsAndApprovalsAPI/v1/members/0/{mid}/service_requests/<uri>'` with
   `{"service_request_type_code":1,"is_draft":false,"member_id":"{mid}","member_id_code":"0","body":"<≤100 chars>","return_phone_number":"<phone>","treatment_date":"<YYYY-MM-DD>|null","extended_properties":{"obligation_details":{"service_provider":{"service_provider_code":…,"service_provider_name":…,"service_provider_type_code":…},"department":{"clicks_code":<provider_scope>,"service_group_code":<provider_code>,"service_group_type":<provider_type>,"department_description":<hebrew_text>},"doctor_referral":{"doctor_referral_code":<referral_number>,"doctor_referral_name":<type_referral>},"treatment_array":[{"treatment_code":<cpt_code>,"treatment_name":<hebrew_text>,"health_ministry_code":<display_code>,"feature":<attribute>,"as400_serial":"<sequence, 2 digits>","amount":1}]}}}`.
- Abandon an unsent draft: `write <p> DELETE 'RequestsAndApprovalsAPI/v1/members/0/{mid}/service_requests/<uri>'`.
- Not by this form: CT/MRI/PET commitments.

### Message the doctor or office — CommunicationWithDoctorAPI, quota 4 per quarter per field (5 at 70+)
- Terms accepted? `get 'MainAppAPI/v1/members/0/{mid}/approvals/6'` → `is_approved`; if false, once: `write <p> PATCH 'MainAppAPI/v1/members/0/{mid}/approvals/6'`.
- Subjects: `get 'CommunicationWithDoctorAPI/v1/content/wizard/medical_forms'` → `{content,…}`.
- Doctors: `get 'CommunicationWithDoctorAPI/v1/members/0/{mid}/inquiries/service_providers'` → `family_doctors[]`, `connected_doctors[]` (`service_code` 10 family, 11 child, 12 women, 59 geriatrics; `doctor_type`, `object_id`, `employee_id`…).
- Quota (read): `post 'CommunicationWithDoctorAPI/v1/members/0/{mid}/inquiries/eligibility' '{"service_code":10,"is_from_recommendation":false,"patient_codes":""}'` → `requests_count`/`limit_count`, `valid_status` 2 = limit reached. Tell the user the count before asking to send.
- Unread messages that need acknowledgement block a new request: `get '…/read_status/counters'`.
- Send: `write <p> POST 'CommunicationWithDoctorAPI/v1/members/0/{mid}/inquiries'` with `{memberId, memberIdCode:"0", type:"medical_form_request", patient_full_name, patient_age, patient_phone, is_from_recommendation:false, is_structured_request:true, is_team:<doctor_type>, …<the chosen doctor object>, is_general_request:true, general_question_subject:"<text>"}` (prescription: `is_prescription_request`, `prescription_largo_code_list`; documents: `is_approval_request`, `approval_request_details[]` from the wizard) → `{request_id}`; 0 = failed. One message may combine several subjects (saves quota). No attachments.

### Visit without a card (ביקור ללא כרטיס) — DirectorshipAPI, captured in the site (nothing sent)
- `write <p> GET 'DirectorshipAPI/v1/members/0/{mid}/allow_no_card_visit?reason_code=<n>'` — the site's "לקבלת אישור" button; reason = the radio order: 1 שכחתי כרטיס, 2 הכרטיס אבד, 3 כרטיס לא תקין, 4 הכרטיס נגנב, 5 אחר (1 seen live, 2–5 by order only). Issues an approval valid 14 hours; answers `{"valid_until_date":"…"}` in Israel local time (verified live). A state-changing GET: `get` refuses it. Page: `/sonline/directorship/NoCardVisit/Lobby/`. Ordering a new magnetic card: `/sonline/directorship/ordermagneticcard/lobby/` (not mapped).

### Book or cancel an appointment — AppointmentOrderAPI
- Who to book with ("book again"): `get 'AppointmentOrderAPI/v1/members/0/{mid}/providers/appointment_service_providers?is_minor=false'` (true for a child) → `object_type`, `object_id`, `employee_id`, `pactitioner_name_title`, `profession_areas`, `clinic_address`… (verified).
- **Fixed (site captured in the browser):** `action_type` is the STRING `"1"` in visit_types and provider_appointments (the number 1 → HTTP 500); bodies are flat (no `data` wrapper). Verified live.
- Then reads: `post '…/appointments/eligibility' '{object_type,object_id,employee_id,action_type:1}'` (`is_eligible`, `future_appointments`) → `post '…/appointments/visit_types' '{"object_type":"S","object_id":"…","employee_id":"…","action_type":"1"}'` → `visit_types_eligible[]` (`code` e.g. `00001` ביקור רגיל / `000GH` טלפוני / `000SV` וידאו, `description`, `duration`, and the first free slot `appointment_date` + `appointment_time`) → `post '…/appointments/provider_appointments' '{"object_type":"S","object_id":"…","employee_id":"…","action_type":"1","visit_type":"00001","query_month":null,"query_date":null,"from_time":null,"to_time":null,"last_period_date":null}'` → `{query_month, first_available_date, available_days[], appointments.appointment[]: {date, parent_facility_code, facility_code, provider_id, provider_role, calendars_counter, replacement_provider}, result_code}`; `query_month:"YYYYMM"` for another month; `result_code` "00" ok, "F4" none this quarter.
- One day's slots: same provider_appointments body with `"query_month":"YYYYMM","query_date":"YYYY-MM-DD"` (verified).
- Book (verified live): `write <p> POST 'AppointmentOrderAPI/v1/members/0/{mid}/appointments/summon_appointment'` with `{visit_type, calendars_counter, facility_code, provider_role, parent_facility_code, appointment_date:<slot.date>, provider_id, phone_for_contact}` (all from the slot row; phone = `"0"+phone_prefix+phone_no` of the `current_customer_info.phones[]` (only as `PHONE=$(node $M get <p> 'TokenServerAPI/v4/members/token/full?checksum=&sr_id=' | jq -r '[.current_customer_info.phones[] | select(.phone_type=="נ")][0] | "0"+(.phone_prefix|tostring)+(.phone_no|tostring)')`; never print that response: it holds the session token; `MainAppAPI/v1/members/0/{mid}` has no phones) entry with `phone_type=="נ"`, built in a shell variable so it is not printed) → `{appointment_id, error_code:"00", can_set_more, allow_registration_waiting_list}`; `error_code` "98" = failed.
- Move to another slot, same provider (verified live): `write <p> PUT 'AppointmentOrderAPI/v1/members/0/{mid}/appointments/update_appointment'` with `{appointment_id:<future row id>, parent_facility_code, facility_code, provider_id, provider_role, updated_appointment_date:<new slot.date>, visit_type, calendars_counter, phone_for_contact}` (new slot's fields) → `{appointment_id (unchanged), error_code:"00"}`.
- Cancel (verified live): row from `post 'AppointmentOrderAPI/v2/members/0/{mid}/appointments/future'` (rows with `id`, `date`, `object_type`, `object_id`, `employee_id`, `external_id`, `provider_name`…) → `write <p> DELETE 'AppointmentOrderAPI/v2/members/0/{mid}/appointments/cancel?appointment_id=<id>&object_type=<t>&object_id=<o>&employee_id=<e>&appointment_date=<date>&external_appointment_id=<external_id or 0>'` (no body) — `external_id` is often `""`: send `0` then; send `appointment_date` as is (`YYYY-MM-DDTHH:MM:SS`, not `%3A`-encoded). Either mistake gets an empty `{}` reply and nothing is cancelled; only `{"result_code":"00"}` means done.
- Not enabled: replace provider (`replace_for_different_provider`), waiting list.
