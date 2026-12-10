# Learned areas (mapped as they were asked for)

Added by the "Unknown area → learn it" flow in SKILL.md. One section per area: what it answers, the
exact calls, the fields that matter, and how it was verified. Public-safe: no ID numbers, names,
birth dates, phones, addresses or medical values of real people — describe shapes, not data.
Recipes only: a new POST read or any write needs a reviewed code change (READ_POSTS / WRITES), not a line here.

## Vaccinations (חיסונים) — MedicalFileAPI, verified live
- Groups: `get <p> 'MedicalFileAPI/v1/members/0/{mid}/vaccinations_grouped'` → `{timeline[]: {vaccine_group_code,
  vaccine_group_name (space-padded), vaccinations_amount, first_date, last_date, hash, timestamp}}`.
- Doses in one group: `get <p> 'MedicalFileAPI/v1/members/0/{mid}/vaccinations?vaccine_group_code=<code>&birth_date=<bd>'`
  → `[{vaccine_name, vaccine_code, vaccination_date, age_on_vaccination, vaccination_place, operator_name, source,
  record_id, virtual_key, is_link_document, is_remark, is_reminder}]`.
  `<bd>` = the member's `birth_date`, the full ISO string (`YYYY-MM-DDTHH:MM:SS`) URL-encoded; the date alone returns `[]`.
  Pipe it straight into a variable (the member record also holds name, ID and address), never print it:
  `bd=$(node $M get <p> 'MainAppAPI/v1/members/0/{mid}' | jq -r .birth_date)`.
- PDFs (site code, untested): `vaccination/certificates/report`;
  `vaccinations/pdf?vaccine_group_code=<code>&birth_date=<YYYY-MM-DD>&hash=<hash>&timestamp=<timestamp>&is_attachment=false`.
- Not enabled: DELETE `vaccines/<record_id>/summary/<virtual_key>` (the site removes a self-reported dose).

## Lab trends — TestResultsAPI, verified live
- Latest value of every test: `get <p> 'TestResultsAPI/v1/members/0/{mid}/getlatestlabresults'` → `{results[]:
  {group_name, group_values[]: {test_id, test_desc, result, units, min_lim, max_lim, lab_date, is_follow, message}}}`.
- One test over time: `get <p> 'TestResultsAPI/v1/compare/0/{mid}/compare?test_id=<test_id>&date_of_result=<YYYY-MM-DD>'`
  (`test_id` and `lab_date` from the latest list; note `compare/0/{mid}`, not `members/0/{mid}`) →
  `{current_result, other_results[]}`, each `{lab_date, result, units, min_lim, max_lim, test_desc, doc_first_name, doc_last_name}`.
  Use it when explaining a value: "outside the range but a long-standing level" reads very differently from a new jump.
- Followed tests: `get … 'TestResultsAPI/v1/members/0/{mid}/followed/options'` → `[{test_id, test_desc}]`; `followed/counter`.
  Not enabled: PUT `followed/toggletest`.
- PDFs (site code, untested): `getlatestlabresults/report?t=&hash=&irregular_only=false&is_attachment=false`,
  `followed/report?t=&hash=&is_attachment=false`, `compare/0/{mid}/compare/report…`.

## Medicines bought — MedicalFileAPI, verified live
- The prescriptions list (recipes.md § Medications) already says it per row: `purchase_status` (codes from the site's
  code: 1 to buy, 2 partly dispensed, 3 future purchase, 4 bought, 5 bought (partial), 6 expired, 7 medication request)
  and `dispensed_date`.
- Report of bought medicines: `get <p> 'MedicalFileAPI/v1/members/0/{mid}/prescriptions/purchased/report'` → JSON
  `{type: "pdf", base64}`; decode it private: `(umask 077; node $M get … | jq -r .base64 | base64 -d > out.pdf)`. Its header holds the ID and
  address: never Read it whole.

## Letters from Maccabi (מכתבים) — DirectorshipAPI, verified live
- `get <p> 'DirectorshipAPI/v1/members/0/{mid}/letters_for_member?from_date=<YYYY-MM-DD>&to_date=<YYYY-MM-DD>'` →
  `{letters[]: {item_date (DD/MM/YY), letter_desc, letter_type, letter_code, is_doc_exist, name_document, hash,
  mailing_type, recipient_* }}`. The `recipient_*` and `member_id` fields hold names and ID numbers: never print them.
- Letter PDF: not mapped yet (`sitecode <p> 'letters_for_member|name_document'`).
