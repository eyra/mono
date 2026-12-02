# Changelog

## Types of changes

* Added - For any new features that have been added since the last version was released
* Changed - To note any changes to the software's existing functionality
* Deprecated - To note any features that were once stable but are no longer and have thus been removed
* Fixed - Any bugs or errors that have been fixed should be so noted
* Removed - This notes any features that have been deleted and removed from the software
* Security - This acts as an invitation to users who want to upgrade and avoid any software vulnerabilities

## Unreleased

* Fixed - Assignments: a participant who comes back from an external survey to a study they are no member of (also when their place has expired), or to a task they don't have, sees "This task is no longer available to you" with a pointer to the researcher who invited them, in every participant language. Before, Next crashed on the return (AppSignal #64). A task the researcher removed still shows "This task was removed from the study", and a member with the task still completes it and returns to the study, as before. For a SaaS: `Assignment.ErrorHTML.participant_task_unavailable/1` renders the new page. Upgrading: no action needed.
* Fixed - A crashed process becomes an AppSignal error incident again: a LiveView page that crashes, a Task, a GenServer, and a zip export (storage export, assignment setup export) that fails while it downloads. Since April 2026 only crashes in ordinary web requests and Oban jobs became incidents; the rest were only error lines in the logs (146 on prod from 2 November to 2 December). AppSignal 2.16.0 turned its error backend off by default, and that release reached prod in April. A crash in a LiveView's mount, handle_params, handle_event or render, or in a live component, is now reported in the `live_view` namespace with the view (`<View>#handle_event`: the event's name comes from the browser, so it stays out of AppSignal); a crash elsewhere (a LiveView's handle_info, a Task) in the `background` namespace. Request params and session data still don't go to AppSignal. LiveView pages also show up in AppSignal's performance view. For a SaaS: `config :appsignal, :config, enable_error_backend: true` in `config/config.exs`; `Mica.Application` attaches `Appsignal.Phoenix.LiveView` through `Mica.AppSignal.LiveView`, which names handle_event spans without the event; `Frameworks.Utility.ZipDownload.send_chunked/3` replaces `Packmatic.Conn.send_chunked/3` for a download that should report a failure. Upgrading: no action needed. Expect the open crashes to show up as new incidents after the deploy.
* Added - Mica: the host's signing keys for tokens it hands to other parties about a user, such as a questionnaire launch for a survey host (`Systems.Account.Auth.SigningKey.sign/1`, ES256). The public keys are at `/.well-known/jwks.json`, current and previous, each with its RFC 7638 thumbprint as `kid`. Upgrading: set `SIGNING_KEY` to a base64-encoded PEM EC P-256 private key (`openssl ecparam -name prime256v1 -genkey -noout | base64`): on Fly with `fly secrets set --stage SIGNING_KEY=…` and then a deploy, so predeploy checks it; on prod through devops. To rotate, move it to `SIGNING_KEY_PREVIOUS` and set a new one. Without `SIGNING_KEY` (unset or empty) the key set is empty and nothing is signed, also with `SIGNING_KEY_PREVIOUS` set; a malformed key stops the release. Dev and tests make one random key per run
* Fixed - Next: on the Desktop and on the full list of announcements, the summary and the date of an announcement card stay on the same lines whether or not the card is unread. Before, the "Unread" label of an unread card pushed its summary and date down, out of line with the read cards next to it, and they moved up once the announcement was opened. A read card now keeps the label's room, empty. Upgrading: no action needed.
* Changed - Publishing: publishing a study, an advert or a leaderboard still needs the researcher who does it to have a Publish license that hasn't ended or been switched off; membership of a research institute and a place on a pool's list aren't needed. It now goes through the same check as pay-in, for the person who acts and at the moment they publish, so a co-owner without the license is refused even when the study's creator would pass. When it refuses, the dialog no longer says "Interested in publishing?" but lists every reason at once, each saying who can help (support, through the helpdesk page), with a button to the helpdesk; nothing is greyed out. Nothing already online goes offline. For a SaaS: `License.Public.check/4` takes the `:publish` action (`check(user, :publish, target, now)`, any map as target) and returns `{:ok, %{license: license}}` or `{:error, reasons}` (`{:no_license, :publish}`, `{:license_ended, :publish}`); a page builder that uses `Content.PageBuilder` names its action in `handle_publish/3` (`&handle_publish(&1, :publish)`), and `handle_publish/1`, `Content.PageBuilder.handle_request_verification/1` and `Content.Private.can_user_publish?/1` are gone; the dialog is `Content.PublishBlockedView`. Upgrading: no action needed.
* Security - Pay-in: resuming a pending payment on the Participants tab only opens the payment page of one of the study's own pay-ins, the ones its paid-slots block lists. A crafted resume event with the payment id of another study's pay-in shows the same error as an unknown payment and never asks the payment provider; before, it opened that pay-in's payment page in the caller's own browser. It changed no data, then or now. For a SaaS: `Assignment.PaidSlotsLogic`'s `resume_payment` event checks the id against the host's `transactions` assign and refuses it when the host has none. Upgrading: no action needed.
* Added - Pools: the pool admin page has a Researchers tab, between Participants and Settings, where the pool manager keeps the pool's researcher list (UC-LINK-04, part 2). It shows each researcher's name and email address, and who invited them and when. The pool manager types a researcher's full email address; the account with that address shows with Add, and Add puts the researcher on the list at once. A partial or unknown address shows "No one found with this email address.", someone already on the list shows "Already added", and a participant account shows "This is a participant account. Only researcher accounts can be invited."; none of them can be added. Removing a researcher asks to confirm first, also for the last one on the list and for a pool manager removing themselves. While the list is empty, the tab explains that researchers on it can create studies in the pool. A change shows at once on every open admin page of that pool. Only the pool's managers can open the page, and the server checks every invite and removal, so a crafted event from anyone else changes nothing. The search and the list's updates check it too: someone who stops being a manager while the tab is open finds nobody and gets no new list. A removal confirmation left open for someone removed elsewhere doesn't come back when they're added again. English and Dutch copy; the other languages are left empty, as for the rest of the pool admin page. For a SaaS: `Account.PeopleEditorComponent` takes `find_user`, a function that looks the typed address up and returns the account, `nil`, or `{:error, message}` for an account that can't be added, so a list doesn't have to pass every account as `users`; and `confirm_remove_text`, which makes every removal ask to confirm with that text (by default only removing yourself asks). `Account.PeopleHelpers.build_confirm_row/3` takes the confirmation text. `Pool.Public.researcher_account?/1` says whether an account can be put on a pool's list. `Pool.Switch` updates `Pool.ResearchersView` on `{:pool, :researchers_updated}`. Upgrading: no action needed.
* Added - Pools: each pool has a researcher list, kept by its pool manager (UC-LINK-04, part 1: storage, checks, To-do and signal; the Researchers tab follows in part 2, so nothing changes on screen yet). A place on the list is the new `:beneficiary` role on the pool's own auth node; managing the pool, being a participant in it or being on another pool's list, also one of the same organisation, doesn't count. Only researcher accounts can be put on it, and only by a manager of that pool: an owner of the pool's organisation or a system admin, checked on the server for every change. A researcher put on the list gets the To-do "You can now create <pool> studies", which opens their projects; it is cleared when they are removed. For a SaaS: `Pool.Public.add_researcher/3` and `remove_researcher/3` (pool, researcher, the pool manager) return `:ok`, `{:error, :forbidden}` when the caller can't manage the pool, and `{:error, :participant_account}` when the account to add isn't a researcher account; adding someone already on the list, also two adds of the same researcher at the same moment, or removing someone who isn't, changes nothing. `Pool.Public.researcher?/2` says whether a user is on a pool's list and `list_researchers/1` gives each researcher with who invited them and when. Every change dispatches `{:pool, :researchers_updated}` with the pool and the researcher; it and the To-do's change run once the change has committed (`Repo.after_commit/1`). The new table `pool_researchers` records who invited each researcher and who removed them and when (`Pool.ResearcherModel`); the To-do type is `Pool.NextActions.CreateStudies`. Upgrading: no action needed; the migration only adds the table. Rolling back: the release before this one can't load a `:beneficiary` role. Nothing in this release puts anyone on a list from the UI; if someone was added (through `Pool.Public.add_researcher/3`), delete those roles and their To-dos first: `DELETE FROM authorization_role_assignments WHERE role = 'beneficiary'` and `DELETE FROM next_actions WHERE action = 'Elixir.Systems.Pool.NextActions.CreateStudies'`. A To-do left behind would come back after upgrading again, with no place on the list for `remove_researcher/3` to clear it.
* Changed - Pay-in: adding participants to a study (pay-in), also for €0, needs the researcher who does it to be a member of a research institute and to have a Pay-in license that hasn't ended or been switched off. The check runs for the person who acts, so a co-owner who doesn't meet a condition is refused even when the study's creator would pass. It runs at the moment of the action, every time: on "Add participants", on "Confirm" in the pay-in form (on the server, so a condition lost while the form is open refuses the pay-in and nothing is charged), and on resuming a pending payment. When it refuses, the paid-slots block on the Participants tab lists every reason at once, each saying who can help (support, through the helpdesk page), with a button to the helpdesk; nothing is greyed out. A payment the provider has already completed still completes through its webhook. Each pay-in records the Pay-in license and the research-institute membership it was made under; a researcher in several research institutes is recorded with their oldest current membership. Running studies keep running and money already paid in stays. Everything about pay-in is behind `:panl_post_launch`, so nothing changes where it's off. For a SaaS: `License.Public.check/4` (`check(user, :pay_in, %{pool: pool | nil}, now)`) returns `{:ok, %{license: license, membership: membership}}` or `{:error, reasons}` with every failing reason (`:no_research_institute`, `{:no_license, :pay_in}`, `{:license_ended, :pay_in}`); `License.Reason.text/1` gives a reason's text, with who can help; `Org.Public.get_research_institute_membership/1` gives a user's oldest current research-institute membership; `Fund.Public.create_pay_in/4` takes the grounds the check returned and records them, and checks nothing itself (`create_pay_in/3` is gone); `Fund.PayInRequestForm` and the hosts of `Assignment.PaidSlotsLogic` (such as `Assignment.ParticipantsView`) now need `pool`, the study's pool or `nil`, among their assigns, which the check is given. Upgrading: a migration adds `transactions.license_id` and `transactions.org_membership_id`, each with an index, empty on earlier pay-ins, and gives every current organisation member without a membership record one (added by no one, from when they became a member), so their pay-ins can record it. Rolling back drops the two columns and keeps those membership records. Nobody holds a Pay-in license until support gives it (Admin → Users → Licenses), so testers need one first.
* Security - Funding: only system admins can make a test deposit on the Funding page (`/funding`); the server checks it. A creator still sees their funds and balances, without the Deposit money button, and a crafted deposit event from a creator's page changes nothing. A test deposit credits a fund with no payment, and that balance is what an advert's funding and budget checks read. For a system admin, Deposit money opens its dialog again; before, the Funding page showed no dialog at all. A test deposit on a currency without a bank account says to add one under Bank accounts on the System tab of the Admin page; before, the page crashed. For a SaaS: `Fund.Public.make_test_deposit/3` takes who deposits and returns `{:error, :forbidden}` for anyone but a system admin and `{:error, :no_bank_account}` when the fund's currency has no bank account; `make_test_deposit/2` is gone. `Fund.DepositForm` takes `user` (who deposits) instead of `target`. Upgrading: no action needed.
* Added - Next: the native app's Home is for LISS panel members. A user who signs in through Centerdata gets the `liss` profile and keeps it, also when signing in with an email code later. Their Home shows an illustration, a link to the LISS panel page, a welcome and the questionnaires to start: the published assignments they are a participant of (the LISS CSV import puts them there) that they haven't finished, the most recent first, each opening its assignment. The LISS panel page (`/bff/page/panel?panel=liss`) lists the questionnaires to start and the finished ones, which open nothing, and links to the helpdesk (`/bff/page/helpdesk?panel=liss`): the LISS helpdesk's email, phone and opening hours. A user without a profile, also a Panl member, sees "Not quite yet": for now the app is only for the LISS panel. The app's Home no longer shows the To-do (next best action), the rewards, the marketplace or the history, and doesn't link to their pages; the web Home is unchanged and still shows them. The copy is in every participant language. The Home illustration and the empty-state illustration are the Figma exports; the LISS logo and the helpdesk, mail and phone icons in `priv/static/images/liss/` are crops of the designs until their exports exist. Upgrading: the migration adds `users.profiles` (empty); the seeds give `liss` to users who already signed in through Centerdata, on every deploy and only once each. A first Centerdata sign-in while the release rolls out can land on an old machine, which doesn't give the profile; that user's Home shows "Not quite yet" until they sign in through Centerdata again or the next deploy's seeds give it.
* Added - Mica: a user has profiles, names the SaaS gives (`Account.Public.add_profile/2`, `has_profile?/2`) and Mica stores as they are. A sign-in through an identity provider dispatches `{:user, :provider_signed_in}` with the user and the provider module, at the first sign-in and at later ones. For a SaaS: a system can serve a BFF page in place of another system's with `override_bff_pages/0`, as `override_routes/0` does for routes; two systems replacing one page fail at boot. The mica-bff spec is 0.3.0: a section's `style` and `present`, the `image` and `page_title` blocks, and the `panel` and `helpdesk` pages. Upgrading: no action needed.
* Security - Assignments: with paid slots on, a save on the Participants tab leaves the number of participants as it is, so a crafted save event that sends one changes nothing; that number only grows through a pay-in. Before, the form saved a number it doesn't show. Without paid slots, the number is saved as before. For a SaaS: `Assignment.GeneralForm` drops `subject_count` from a save when its `content_flags` have `paid_slots: true`. Upgrading: no action needed.
* Fixed - Organisations: on the Members tab, "Added by" puts the comma right after the name, also when the stored name ends in a space, as a name without a last name can ("Added by test, today at 13:13"; before, "Added by test , today at 13:13"). The same name, without spaces at its start and end, now shows wherever a person's name comes from `Account.User.label/1`: the order of members and participants, the user in Admin → Users' Licenses dialog, a leaderboard, the author of an exported assignment setup and the "Created … by" line of an Onyx card. A name of only spaces counts as no name, so the display name or the email shows instead. For a SaaS: `Account.User.label/1` and `Authentication.Subject.name/1` for a user give the same name, trimmed. Upgrading: no action needed; stored names don't change.
* Fixed - Projects: on a project's Overview and on the Desktop, the cards in a row keep their title, tags and info line level with each other. Before, a card whose info line ran onto a second line, such as a Leaderboard's "0 submissions | <deadline>" with three cards in a row, moved its tag up; now the second line only moves down. A card with a banner image next to one without keeps them level too: the card without one leaves the image's height free above its title. For a SaaS: `Frameworks.Pixel.ClickableCard.clickable_card/1` takes `subgrid` (default false, the layout so far): true lays the card's top, title, body and actions on four rows of its grid (CSS subgrid), and `ClickableCard.subgrid_rows/0` gives the classes for each element between the grid and the card; `Project.CardView` uses it. Upgrading: no action needed.
* Security - An email sent in the background that can't be sent, such as a contribution accepted or declined email, writes one error line, `Background email delivery error: template=<template> reason=<reason>`, so it can be alerted on. `template` is the email's template, such as `contribution_declined`, or `unknown`; `reason` is as in the sign-in line below: the transport error, such as `:timeout`, or else the error's module, such as `Bamboo.ApiError` for a refusal by Mailgun; a delivery that exits gives its reason when it is an atom and `exit` otherwise. The line holds no address, subject or body. Before, the failure crashed the background task, and its crash report, which goes to AppSignal, held everything sent to the mail provider, the address, subject and body included. The sign-in line is unchanged, and a failed email is still not sent again. The same holds for the email debug form (`Systems.Email.DebugForm`): a debug email that can't be sent shows "The email could not be sent" in the form and writes `Debug email delivery error: reason=<reason>`; before, the page crashed and its crash report held the email. For a SaaS: `Systems.Email.TaskStrategy` no longer lets any email's delivery crash its task, and `TaskStrategy.reason/1` gives the reason a delivery failed without the email. Upgrading: no action needed.
* Added - A storage delivery that gives up for good writes one error line that a log alert can match: `[Storage.Delivery] gave up after <n> attempt(s): <cause> (job <Oban job id>, storage endpoint <endpoint id>)`. The cause is `delivery error` when the last attempt (the third) returns an error, `exception <module>` when it raises (for example `exception RuntimeError`), or `file not found` when the donation's temporary file is gone, which discards the job at once. The line names no reason, exception message, file contents or endpoint settings, so no credentials; the existing `delivery error` line and the exception's stack trace still name the reason. An earlier attempt that fails and a delivery that succeeds write no such line. The discard's reason now reads `File <file id> not found`: delivery never deletes the file and each job has its own, so a missing file means the donation was lost (removed after the retention period, or with the node's disk), not delivered before. Upgrading: no action needed.
* Fixed - Next: a new Cognitive screening assignment starts in Dutch, as the Scene says; before, it started in English. The researcher can still choose another language on the Participants tab. Other templates keep their default: Questionnaire starts in Dutch, the others in English. For a SaaS: `Systems.Assignment.TemplateExtension` has the optional callback `default_language/0`, the language a new assignment from that template starts with; without it, the assignment starts with `Assignment.Languages.default/0`. Upgrading: no action needed; existing assignments keep their language.
* Fixed - A notification email that can't be sent counts as a failed job: the emails queued as jobs, such as announcements and the emails sent from a pool's page. It is tried 5 times, waiting 1, 4, 10 and 15 minutes in between, so the last try is about 30 minutes after the first, and then shows as a discarded job. Every failed try logs `Email delivery error: <reason>`, and the job keeps that reason. The reason never holds the recipient's address or the email's content: it names the error and, where the provider gives one, the HTTP status, the AWS error type or the connection error (`Bamboo.ApiError: Mailgun answered with an error`, `Bamboo.ApiError: HTTP 400`, `Bamboo.ApiError: :timeout`). Mailgun doesn't pass its HTTP status on to Bamboo's error, so a Mailgun error is logged without one. Before, a failure from the mail provider broke the log line itself: no `Email delivery error` was logged and the job was retried up to 20 times over several days. A failure Bamboo reports as text, rather than as an exception, completed the job with no retry. Sign-in, confirmation and password emails aren't sent as jobs and are unchanged. For a SaaS: `Systems.Email.Delivery` returns `{:error, reason}` with that reason as a string, has `max_attempts: 5` and defines `backoff/1`. Upgrading: no action needed; jobs already queued keep their old `max_attempts` of 20 and wait 15 minutes between their later tries.

* Changed - A sign-in email that can't be sent (the sign-in code, account confirmation, password reset, "already activated" and welcome emails) writes one error line, `Sign-in email delivery error: kind=<kind> reason=<reason>`, so AppSignal can alert on it. `kind` is `otp_sign_in`, `account_confirmation_instructions`, `reset_password_instructions`, `already_activated_notification` or `account_created`. `reason` is the transport error, such as `:timeout` or `:econnrefused`, or else the error's module, such as `Bamboo.ApiError` for a refusal by Mailgun; a delivery that exits gives its reason when it is an atom, such as `:noproc`, and `exit` otherwise. The line holds no address, code or link. Before, the failure crashed the background task that sends the email, and its crash report held everything sent to the mail provider, the address and the code included. Sign-in doesn't wait for the email, as before, and a failed email is still not sent again. For a SaaS: the Mailgun and SES mailers of `Mica.RuntimeConfig.mailer/2` send `deliver_later` emails through `Systems.Email.TaskStrategy`, which works like Bamboo's own strategy for other emails; `Account.UserNotifier.deliver_account_created/1` is new. Upgrading: no action needed.
* Changed - The Feldspar metrics in AppSignal (`feldspar_donate_*` and `feldspar_log_*`) are tagged only with values the server checked, so a request can no longer create a series by sending made-up values. `assignment_id` is an assignment the signed-in user is a participant or tester of, `task` is one of that assignment's own workflow items, and `group` is that item's group, lowercased, as the server knows it; on a log line, `level` is one of `debug`, `info`, `warn` and `error`. A task the assignment doesn't have leaves out `task` and `group`, and a log line about an assignment the user isn't in leaves out all three. A request that fails before these checks (`not_authenticated`, `invalid_level`, `rate_limited`, `file_read_error`, `missing_assignment` and `not_participant`) sends its error metric with only its `reason`, and a rate-limited log line also with its `level`. Before, all four tags were copied from the request as sent, also when it was refused. The log lines of a donation that fails after the participant is known (no storage endpoint, scheduling or storage failed) now also name the participant (`feldspar_participant`) and the assignment as the server parsed it (`feldspar_assignment_id`), like the "Donation stored" line; the other log lines are unchanged. Upgrading: no action needed; series for values the server doesn't know stop receiving data.
* Changed - The Feldspar metrics in AppSignal (`feldspar_donate_*` and `feldspar_log_*`) no longer carry a `participant` tag, so AppSignal keeps one series per assignment, task and group instead of one per participant, and totals per study or for the platform can be charted and alerted on. The log lines keep `feldspar_participant`, so AppSignal Logging still shows everything one participant did. The `reason` tag of `feldspar_donate_error_count` and `feldspar_log_error_count` takes a fixed set of values: `not_authenticated`, `rate_limited`, `file_read_error`, `missing_assignment`, `not_participant`, `no_storage_endpoint`, `scheduling_failed` and `storage_failed` (donate), and `not_authenticated`, `invalid_level` and `rate_limited` (log). A failure to store a donation is `storage_failed`; before, it was the file error itself, such as `enoent`, which the log line still names. Upgrading: a dashboard or trigger that filters on `participant`, or on a file error as `reason`, needs to drop that filter or use `storage_failed`; the old per-participant series stop receiving data.
* Added - Licenses: the researcher is notified about their licenses, as a To-do. When support gives a license or gives it again, the To-do says which license and until when. When support switches one off, it says which license, that new pay-ins or publishing are refused while running studies keep running, and opens the helpdesk page to ask support. From 14 days before a license's end date, counted in Amsterdam time, a To-do says which license ends and when and opens the helpdesk page to ask for an extension. Once the end date has passed, it is replaced by "Your <license> license has ended", which says when, what is refused now, that running studies keep running, and opens the helpdesk page. A researcher has one such To-do per license: each replaces the one before. Clicking a license To-do marks its notification seen: it no longer shows on the To-do page, the Desktop or the menu count, and the next one becomes the Desktop's highlighted To-do. A reminder or "ended" To-do that was seen doesn't come back. Licenses given by no one, such as the transition's Publish licenses, get no "given" To-do but do get the reminder and the "ended" one. Everything about Pay-in is behind `:panl_post_launch`. For a SaaS: `Systems.License.System` with the notifier `License.Notify` (events `license_given`, `license_switched_off`, `license_reminder`, `license_ended` on the `:na` channel) and the cron `license_reminder` (`License.ReminderWorker`, daily at 23:05 UTC, just after midnight in Amsterdam); `License.Public.tell_current/3` (tells the license's current state; a save runs it through `License.TellWorker`, an Oban job on the `default` queue inserted in the save's transaction, which tells a license record once), `tell_if_current/4` (the daily job's tell, skipped when the license changed after the job read it), `remind/1`, `tell_ended/1` and `format_date/1`; the tells about one user's license run one after the other, under a Postgres advisory lock; the To-do types `License.NextActions.Given`, `SwitchedOff`, `Reminder` and `Ended`. Notify: an event declaration can name the next action it shows on the `:na` channel and its priority (`next_action:`, `priority:`), which the channel builds from the event (keyed by its `correlation_id`, its `metadata` as params); the next action's params carry `notify_message_id`; its button from `Notify.Public.open_action/2` opens `POST /notify/open/:id` with the page's CSRF token, which marks the notification seen (`Notify.Public.open_message/2`) and goes where the next action leads; a GET of it (the button opened in a new tab) only goes there (`Notify.Public.message_target/2`); the action also carries where it leads (`destination`), which Mica's app Home (`Home.BFFPage`, served by Self; Next's app Home is the LISS Home and shows no To-do) uses as the button's link, so in the app the To-do opens there and isn't marked seen; `Channel.NA.mark_seen/1` clears only the next action of that message; `Notify.EventType.options_for/1` and `Notify.Public.list_recorded/2` are new. NextAction: `clear_next_action/3` takes `:params` (only a next action whose params hold these values), and a stored next action whose type the release doesn't have is left out of lists and the next best action instead of failing the page. Upgrading: add `license_reminder` to `ENABLED_OBAN_PLUGINS` where reminders should be created (it is on in dev and staging; production needs it at least 14 days before the transition's Publish licenses end, 90 days after their migration ran); on its first run, licenses already ending within 14 days get their reminder and licenses already past their end date get the "ended" To-do. Rolling back: the release before this one can't show the four license To-dos, and its To-do page and Desktop fail to load for a researcher who has one; the same holds on an old machine while the rolling deploy runs. Before rolling back, delete them: `DELETE FROM next_actions WHERE action LIKE 'Elixir.Systems.License.NextActions.%'`. The notifications stay recorded (`notify_events`, `notify_messages`) and are harmless to the earlier release. After that rollback, rolling forward again doesn't bring back a reminder or "ended" To-do for an end date that was told before the rollback: the daily job counts the recorded notification as told. Support gives such a license again to tell the researcher anew. While the release rolls out, old and new machines run side by side, and an old machine fails the To-do page and the Desktop for a researcher who has a license To-do: support doesn't save licenses until the rollout is done (as for part 1's Licenses dialog).
* Added - Every event the Monitor counts also goes to AppSignal, as the counter `monitor_event_count`, so it can be charted and alerted on there: participants who accept, decline, start or finish an assignment or one of its tasks, views and clicks of a promotion, files and bytes stored per storage endpoint, a storage backend that is connected, notifications and updated account features. The counter goes up by the event's value (the size, for bytes) and is tagged with the keys of the event without the ones that point at a participant (`user`, `account_features`): `topic` and the model it is about, such as `assignment`, `workflow_item`, `promotion`, `storage_endpoint` or `notify`. Resets aren't sent, and an event is only sent once its transaction has committed. The per-participant counts stay in the Monitor. For a SaaS: `Monitor.Public.log/2` and `multi_log/3` emit the telemetry event `[:monitor, :event, :count]` (`%{count: value}`, the tags as metadata) after the commit; `Mica.AppSignal.TelemetryHandler` turns any `[:system, :action, :count]` into the counter `system_action_count`, incremented by `count`; `Mica.Repo.after_commit/1` runs a function once the outermost `Repo.commit/2` of the process has committed and drops it on a rollback. Upgrading: no action needed.
* Changed - Licenses: support gives a researcher a Publish license and a Pay-in license, each until an end date. On Admin → Users, a creator's [Verify] / [Unverify] button becomes [Licenses]: a dialog with Publish and Pay-in, each switched on or off, with an end date of 30 days, 60 days, 90 days, 1 year or a custom date after today; giving a license again sets a new end date. A license counts through its end date in Amsterdam time; after that it is off until support gives it again. Under Pay-in, and only there, the dialog names the researcher's research institute or warns that they have none; both licenses can still be switched on. Only system admins can save licenses; the server checks it. Each change records the license, its end date, who gave or switched it off and when, and stays after the license ends. Publishing now needs a Publish license that hasn't ended, instead of a verified account. No sign-up gives a license any more (email code, email, Google, Apple, SURFconext). The Users list loses its "Verified" line and its Verified / Unverified filters, and the Users list and announcements filter on Publish and on Pay-in instead. Everything about Pay-in is behind `:panl_post_launch`; Publish isn't. For a SaaS: `Systems.License` with `License.Public.active?/3`, `save/4` (system admins only, else `{:error, :forbidden}`), `grant/4` (unchecked, for seeds and scripts), `list_user_ids/2`, `end_date/2` and `today/1` (the date in Amsterdam, where end dates count); saving dispatches `{:license, :updated}`. `Systems.Account.User` no longer has `verified_at`, `Admin.UserFilters` has `:publish` and `:pay_in` instead of `:verified` and `:unverified`, and `Account.Auth.Provider.user_attrs/0` no longer takes `:verified_at`. Upgrading: a migration adds the table `licenses` and gives every creator who could publish before (`creator` and `verified_at` set) a Publish license until 90 days after it runs, so support can give them the license in time; a creator support had unverified gets none, and nobody gets Pay-in. The column `users.verified_at` stays until a later migration drops it (`core/docs/schema-deprecations.md`). While the release rolls out, old and new machines run side by side and the old [Verify] / [Unverify] still writes `verified_at`, which the migration has already read: support doesn't verify or unverify creators until the rollout is done (or checks the creators it changed in the Licenses dialog afterwards). Rolling back drops `licenses`: every license and its history is lost, and publishing reads `verified_at` again, which no sign-up after the upgrade has set. Switching a license off never clears `verified_at`, so after a rollback a researcher whose Publish license support switched off, or whose transition license ended, can publish again until support unverifies them.
* Fixed - Organisations: on the Members tab, a Remove that isn't saved keeps the member's row. Before, an owner removed while the tab was open could still click Remove: the person stayed a member, but their row disappeared until the page was reloaded. The same holds wherever `Account.PeopleEditorComponent` is used. For a SaaS: the component no longer drops the person from its own list; it sends `{:remove_user, %{user: user}}`, and its host saves it and passes the new `people` and `users`, as Mica's hosts already do. Upgrading: no action needed.
* Fixed - Organisations: on the Members tab, an Add that isn't saved adds no row. Before, an owner removed while the tab was open could still look up an account by email and click Add: nothing was saved, but the account showed in the list with its name and photo until the page was reloaded. The same holds wherever `Account.PeopleEditorComponent` is used. For a SaaS: the component no longer adds the account to its own list; it sends `{:add_user, %{user: user}}`, and its host saves it and passes the new `people` and `users`, as Mica's hosts already do. Upgrading: no action needed.
* Security - Organisations: saving an organisation's settings tab checks again that the user may manage the organisation, so an owner removed while the page is open can no longer rename it; the page says so instead of saving. Domains must be domain names, such as `uni.nl`: a list with something else in it (`%`, `uni_test`, `@uni.nl`, `uni`) isn't saved, and the field says what to enter. The domain match takes a domain literally; before, `%` and `_` in a domain worked as wildcards, so a domain `%` matched every account. On the Members tab, an account found by its email address shows only that address until it's added, without the account's name or photo, and Add adds only the account that search found; before, a crafted Add with any account id made that account a member. The same holds wherever `Account.PeopleEditorComponent` is used. For a SaaS: `Account.PeopleEditorComponent` takes `show_match_profile` (default true); with false, the found account shows only its email. Upgrading: no action needed; domains saved before are matched literally and checked only when they change.
* Added - Research institutes: on an organisation's settings tab a system admin marks it as a research institute (a checkbox; the page shows who set the mark and when) and can remove the mark. The Admin → Organisations list tags it "Research institute". Members are added as before on the Members tab, by system admins and by the organisation's owners: everyone on the organisation's email domains at once, or one person by their account's email address, also outside the domains. Each member now shows who added them and when. A member can now be removed even when they're the only one. Only system admins change an organisation's domains and identifier and create, archive or choose owners for organisations; the server now checks this, so a crafted event from an owner's page changes nothing. For a SaaS: `Org.Public.add_member/3` and `remove_member/3` take who adds or removes (`Org.MembershipModel` records it, the `:member` role stays the membership), `Org.Public.list_memberships/1` replaces `list_members_with_added_at/1`, `Org.Public.mark_research_institute/3` sets or removes the mark (system admins only, else `{:error, :forbidden}`), and `Org.Public.list_research_institutes/1` gives the research institutes a user is a member of (marked, not archived). Upgrading: the migration adds `org_nodes.research_institute_at` and `research_institute_by_id` and the table `org_memberships`; members added before have no "added by". Rolling it back drops them: who added and removed each member, and which organisations are research institutes and who marked them, are lost and don't come back when migrating up again; the memberships themselves (the `:member` roles) stay. If older code removes a member during a rolling deploy or after a rollback of the code only, adding that person again closes the record left open and starts a new one.
* Removed - The `/user/settings` page is gone, so researchers can't change their email address for now; a page no menu linked to. Its email change, the confirmation link `/user/settings/activate-account/:token` and its password form all answer 404. A password is still set through `/user/reset-password`. The "Update email" email is gone too. For a SaaS: removed are `Systems.Account.SettingsController` and `SettingsHTML`, `Account.Public.change_user_email/2`, `apply_user_email/3`, `update_user_email/2`, `deliver_update_email_instructions/3` and `update_user_password/3`, `Account.UserNotifier.deliver_update_email_instructions/2`, `Email.Factory.update_email_instructions/2` and `Account.UserTokenModel.verify_change_email_token_query/2`. Upgrading: a migration deletes the confirmation tokens of email changes (`users_tokens` with context `change:…`), so a link sent before the upgrade no longer works (404); rolling back doesn't restore them.
* Fixed - Lists in rich text, in every rich-text editor and wherever the text is shown: a list item that runs onto more lines continues each line under the start of its text, in numbered and bulleted lists and in sub-lists; before, the following lines started at the left edge, under the number or bullet. Numbers, bullets and the indent of sub-lists stay where they were. Upgrading: no action needed.
* Changed - Mica: the BFF takes mica-bff at `4884f4f` (mica-bff#21 to #25). A page whose markup nests regions more than 32 deep is refused like other bad markup: `Systems.BFF.Blocks.view_model/2` raises, so the page answers 500. A list prop that holds `nil` now fails its page the same way, like a `nil` required prop; before, it was sent as `null` in the list (mica-bff#21). Today's pages nest at most one level, and their list props (an advert's tags, a filter's options) can't hold `nil`, so no page is refused. The wire format and the spec version (0.2.0) are unchanged. Upgrading: no action needed.
* Changed - Next: links to Next pages open in the browser, also on an iPhone with the Next app installed. The app links (`/.well-known/apple-app-site-association`) list no pages anymore, only `webcredentials` for the sign-in sheet: for now the native apps don't start studies from invitation links (`/assignment/*`), and their home page will list the participant's assignments instead. Before, iOS opened `/assignment/:id` in the app, so a panel link showed the study to the app's own user and answered 403, and the page an external survey returns to could go to the app's user instead of the participant. A panel link's entry now sends the participant to `/assignment/:id?via=affiliate`. An app user who takes an external survey from the app (the app opens it in the browser) also comes back in the browser, where they aren't signed in: they sign in there before their task is marked done, and don't get back to the app. Upgrading: iOS reads the app links when the app is installed or updated, and through Apple's cache, so a phone may keep opening such pages in the app for up to a day after the deploy.
* Added - Next: `GET /.well-known/assetlinks.json` (Digital Asset Links) vouches for the Android apps the environment lists, so the Next Android app can take its identity-provider sign-in back from the browser once it does that sign-in. Which pages open in the app is the app's manifest's choice, not this file's. Upgrading: set `ANDROID_APP_CERT_FINGERPRINTS` only once the Android build in use claims no `/assignment/` links (next-android#6); an earlier build would open invitation links in the app. Set it to `<package>=<SHA-256 fingerprint>` for each certificate of the environment's own app (`co.eyra.next=14:6D:E9:…` on prod, with the Play App Signing certificate; `co.eyra.next.dev=…` on dev), separated by commas or whitespace. A malformed entry stops the release at its config check: Fly's deploy log names the entry's position, the AWS config check only `runtime.exs`. On Fly, set it with `fly secrets set --stage` and then deploy: `fly secrets set` alone restarts the machines without the config check, and a malformed value would keep them from booting. Without the variable the file answers 404.
* Added - A Feldspar Tool can tell participants apart: the `live-init` message also carries `participant_task`, an opaque string that is the same for one participant in one task of an assignment, across reloads and tabs, and differs for another participant, another task and another assignment, a copy included. It is a keyed hash of the participant's crew task id (HMAC-SHA256 with a key derived from the endpoint's `secret_key_base`, 128 bits in base64url), so it stays the same on every node and after a deploy, and a Tool can't read the id from it. Rotating `secret_key_base` changes it, so a run a Tool saved before starts again. A Tool that saves state in the browser can put it in its storage key, so a participant who uses a browser after another one doesn't continue that one's run. For a SaaS: a host of `Systems.Feldspar.ToolView` can pass `participant_task` in the live context, as the assignment task views do; without it, `live-init` is the same as before. Upgrading: no action needed; a host that doesn't pass it and a Tool that ignores it work as before.
* Fixed - Lists in rich text, in every rich-text editor and wherever the text is shown: in a numbered list of ten or more items, each number stays on one line next to its text (before, from 10 on, the number wrapped above its dot in the editor and ran into the text when shown), and the texts of all its items line up. A sub-list, numbered or bulleted, is indented under the text of its item, and the next item of its parent list follows it without a gap; before, it sat at the same indent as its parent list, with a gap below it. A bulleted sub-list in a numbered list shows bullets and no longer shifts the numbering of the list around it; before, its items showed numbers over the bullets and counted as items of the outer list. Bulleted lists and numbered lists of fewer than ten items look as before. Upgrading: no action needed.
* Added - Next: the Announcements section on Desktop shows a number behind its title, like Recent items: the number of announcements it shows (at most six). For a SaaS: a Desktop section can show a number behind its title with the optional `count/1` callback of `Systems.Desktop.Section`. Upgrading: no action needed.

## \#37 2026-11-25

* Changed - Mica: each SaaS has its own endpoint and router, built from Mica's macros (`use MicaWeb.Endpoint`, `MicaWeb.Pipelines`, `Mica.SaaS.Routes`, `MicaWeb.BaseRoutes`): Next runs `NextWeb.Endpoint` and `NextWeb.Router`, Self `MicaSaasWeb.Endpoint` and `MicaSaasWeb.Router`. The routes, their order, the session cookie, the socket paths, the PubSub server and the telemetry prefix are unchanged, so sessions and connected clients survive the upgrade and AppSignal's metric and action names stay the same; log lines that name the module now say `NextWeb.Endpoint`. Live updates (Observatory, next actions, menus) go through `Mica.PubSub` directly instead of through the endpoint. For a SaaS: `Mica.SaaS` gets the required callbacks `endpoint/0`, `router/0`, `title/0`, `sign_in_page/0`, `sign_in_options_page/0`, `member_sign_in_page/1`, `identify_page/1` and `session_path/0`, which `validate!/0` checks at boot, and Mica reaches the endpoint only through `Mica.SaaS.endpoint()`; the endpoint's build-time config is in `<saas>/config/endpoint.exs`, and `runtime.exs` configures the endpoint of the SaaS that runs. Upgrading: in a local `dev.secret.exs` or `test.secret.exs`, rename `config :mica, MicaWeb.Endpoint` to `NextWeb.Endpoint` (`MicaSaasWeb.Endpoint` for Self); a remote `rpc` or `eval` snippet that calls `MicaWeb.Endpoint` uses `NextWeb.Endpoint` or `Mica.SaaS.endpoint()`.
* Added - Mica: a registry of tool types, project item types and directors, which nothing reads yet. For a SaaS: `Mica.System` gets `tools/0`, `project_items/0` and `directors/0` (empty by default); a tool type implements `Mica.Tool`, an item type `Mica.ProjectItem`, read through `Mica.Tools`, `Mica.ProjectItems` and `Mica.Directors`. At boot `validate!/0` refuses a duplicate type name, the reserved name `none`, a schema two types share, a tool whose `ToolModel` key isn't its type, and a director two systems declare. The unused `Alliance.Public.delete_tool/1` is removed. Upgrading: no action needed.
* Changed - Mica depends on live_nest from novasoftwarefoundation/live_nest, tag 0.1.5, the same code as before. Upgrading: no action needed.
* Changed - The BFF answers a page with its view model, `{"blocks": [...], "markup": [...]}` (mica-bff#20): every block carries an `id` (`"rewards"`, `"participation/assignment/7"`), and on `GET /bff/page/home` the bordered boxes around the rewards, the marketplace and the history are `border` markup from their first block to their last, by id, instead of `section_begin` and `section_end` blocks. The history and marketplace pages have no markup. The server raises instead of sending markup that doesn't nest or that names an id two blocks have; two blocks with one id and no markup on it are sent as they are. For a SaaS: a BFF page module implements `view_model/2`, which returns `{blocks, markup}` for the user and the page's params, and every block struct needs an `id`; the controller sends `Systems.BFF.Blocks.view_model/2`. Upgrading: a SaaS's BFF page module implements `view_model/2` instead of `blocks/1`; one left on `blocks/1` (or on `blocks/2` from a development build) compiles with only a warning and answers its page with a 500. An app that doesn't read markup shows home without its boxes, its blocks in the same order; next-ios draws the boxes again once it renders `BFF.Page.tree()`.
* Fixed - A study the user takes part in and also tests (opening a study's content page makes its participant a tester) shows once in their history, on the web home and on `GET /bff/page/home` and `GET /bff/page/history`; before, it showed twice and counted twice. Upgrading: no action needed.
* Added - The BFF's marketplace page (`GET /bff/page/marketplace`) filters like the web marketplace, on the params `year` and `query` from the mica-bff spec: a `filter` block with the years studies were published (All first) and a `search` block. Each option links to the page with that year and the current search kept (`?query=sleep&year=2025`); the search links to the page with the current year, and the app adds the typed text. The year keeps the studies published that year, the search those whose title has every word; a year the marketplace doesn't have, or one that doesn't parse, counts as All. The heading counts the studies shown, and "No studies found." replaces them when none match. For a SaaS: a BFF page module gets the page's params from the spec, typed (`%{year: 2025}`), in `view_model/2` (see the view model entry above). Upgrading: a native client needs the `filter` and `search` blocks to filter; one without them shows every study, as before.
* Fixed - The app's marketplace shows every study the heading counts, also those without a title: the BFF sends such a study as an `advert` block with an empty title, on `GET /bff/page/home` and `GET /bff/page/marketplace`. Before, it sent no title, which the mica-bff spec requires, so the app left the study out. Upgrading: no action needed.
* Fixed - A screen reader reads the status of a project item card or an advert card ("Online", "Concept", …) once; before, VoiceOver read it twice ("Online, Online"), because the arrow next to the status had the status as its alternative text. The arrow is now decorative, and so is the card's cover image (also on hero banners), which had no alternative text at all. Upgrading: no action needed.
* Added - The BFF serves two more pages, `GET /bff/page/history` (every study the user took part in) and `GET /bff/page/marketplace` (every study open to them), behind the same feature flags as their sections on `GET /bff/page/home`; without them a page has no blocks. Home now shows the first three studies of each section. As on the web home, the marketplace's "See all" shows whenever it has a study and now links to that page instead of the web marketplace; the history's "See all" shows when there are more than three. Upgrading: a native client must open a `/bff/page/…` link as a BFF page (next-ios does since #52); one that opens it as a web page shows the page's JSON.

## \#36 2026-11-18

* Fixed - Cards (projects, project items, and every other clickable card) can be reached with Tab and opened with Enter or Space, and show the keyboard focus ring. The "more" toggle under a card is its own Tab stop with a name for screen readers ("Show actions", "Hide actions"); opening or closing the actions keeps focus on the toggle, and neither opens the card. The actions themselves (such as Rename, Admins and Delete) can't be reached with Tab yet. A screen reader names a card by its title and reads the rest of the card (status, tags, counts) as its description; a card without a title is named by its content. Upgrading: no action needed.
* Security - Dependency updates for published advisories: cowboy 2.21.0 (EEF-CVE-2026-115701, memory exhaustion from pipelined HTTP/1.1 data), cowlib 2.22.0 (EEF-CVE-2026-113431, HTTP/2 header amplification; EEF-CVE-2026-43966, response splitting) and ecto 3.14.3 (EEF-CVE-2026-118391, unbounded query cache growth). Also tesla 1.23.0, vix 0.43.0, websock_adapter 0.7.2 and quic 2.1.4, and the bamboo_phoenix fork with its fix for email templates in modules that aren't loaded yet. Upgrading: no action needed.
* Changed - A data donation participant is finished once their donation and questionnaire tasks are, whether or not they marked the manuals (Manual, Request manual, Download manual) as done: the done screen appears right away, without a reload, and their participation is completed, the panel gets `assignment_finished` and the Monitor counts them. `assignment_finished` now goes out once, at the task that finishes the required tasks; a manual marked done later sends its `task_finished` but no second `assignment_finished`, where before every later completion sent it again. A participant whose required tasks are done but who wasn't finished then (such as one who did the donation and questionnaire before this upgrade) is finished the next time they open the assignment (testers excepted). A participant is notified once: the Monitor's finished event, which every `assignment_finished` has logged, marks who already got it, so a participant who has it gets nothing new, whether they finished before participations recorded completion or pressed "Next, I am done" early. A participant who pressed "Next, I am done" before their last required task still gets `assignment_finished` when that task completes. When two required tasks complete at the same moment, exactly one of them finishes the participant. Other templates keep requiring all their items. For a SaaS: workflow items have a `required` flag (`Builder.LibraryItemModel.required?`, default true, copied onto the item by `Workflow.Public.add_item/4`); `Assignment.Public.required_tasks_finished?/2` replaces `Crew.Public.finished?/1`, which is removed. Upgrading: the migration adds `workflow_items.required` and turns it off for the manuals of existing data donation workflows; nothing else runs at the upgrade.
* Changed - Counting monitor events (views and clicks on promotions, started and finished participants on an assignment, stored files per endpoint) uses a new index on `monitor_events.identifier` instead of reading the whole table. Upgrading: no action needed; the migration builds the index concurrently on deploy, without locking the table.
* Fixed - Uploading a Feldspar app refuses a zip without `index.html` at its top level, with the message that the file isn't a Feldspar app; the task keeps its earlier app. Before, any valid zip was accepted (for example a data export), and the participant's task then showed a spinner that never ended. A zip whose entries start with `./` (as `tar -a -cf app.zip .` makes them) counts as having `index.html` at its top level, and the S3 storage now stores its files without the `./`; before, such an app didn't load from S3. For a SaaS: `Systems.Feldspar.Public.store/2` returns `{:error, :no_index_html}` for such a zip, on both the local and the S3 storage. Upgrading: no action needed; apps already uploaded are not checked.
* Fixed - Consent changes only apply to future participants. Switching consent on, or off and on again, in an assignment's settings no longer asks participants who joined while consent was off, finished ones included; before, they saw the consent screen on their next visit, and tapping No ended their participation. A participant who signed any version of the text is never asked again. A participant who joined while consent was on and never said yes (or said No and came back) is still asked. Switching consent off now keeps the consent text and the record of who gave consent, and switching it on again brings them back; the confirmation when switching off a changed text says so. Testers still preview the latest text. The consent settings now tell researchers who is asked when they choose "Show": not participants who joined while the page was skipped or who already gave consent, but again those who joined while it was shown before and never said yes. The progress export changes with it: an assignment with consent off that has signatures keeps its Consent column, and a participant who joined while consent was off shows "n/a" instead of "no". Upgrading: run the migrations (new column `assignments.consent_periods`); existing assignments with consent stay on, counted from when their consent text was created. Earlier versions didn't record when consent was switched off, so for an assignment switched off and on before the upgrade, participants who joined in an earlier consent period and never signed, including those who said No, now take part without being asked (accepted, d-0188). During a rolling deploy, don't switch consent on or off until every node runs the new version: an older node still reads an assignment switched off on a new node as consent on. If an older node switches consent off during the deploy and it is switched on again later, participants who joined while it was on before and never signed are not asked, also after the rollout. If an older node switches consent off and on again during the deploy for an assignment this version already switched off and on, participants who joined while it was off are asked after the rollout, until they sign. To roll back, first run `Mica.Release.rollback(Mica.Repo, 20261111150000)` (for example `bin/core eval 'Mica.Release.rollback(Mica.Repo, 20261111150000)'`), then deploy the older image right after it: between the two steps the running version can't load assignments (`undefined_column`), so every page or job that reads one fails until the older image is live. An older image alone shows consent on again for assignments switched off since the upgrade. Rolling back drops the recorded consent periods: after upgrading again, an assignment with consent on counts as on since its consent text was created, so participants who joined while it was off and never signed are asked.
* Changed - Mica: the BFF's `home` page (`GET /bff/page/home`) shows what the web home shows a signed-in user, in the same order and behind the same feature flags: the highlighted To-do (`next_best_action`), the rewards per status with the payout or donation note, the Panl marketplace (its count, logo, up to 3 studies as `advert` blocks and "See all") and the studies the user took part in (`participation` blocks). As on the web, the rewards, the marketplace and the history each sit in a bordered group (`section_begin` with `border`, then `section_end`). Before, it sent every To-do as a `card`. Amounts are formatted by the server and labels follow the user's language. For a SaaS: the mica-bff spec replaces the `card` block with `next_best_action` and adds `reward_amount`, `advert`, `participation`, `section_begin` and `section_end`, and `section` gets `count` and `image_url`, so `Systems.BFF.Blocks.Card` is gone. Upgrading: no action needed.
* Added - Next: Cognitive Screening assignments with more than one task show a horizontal task list, behind the `probe` flag: a numbered step per task, the current task's intro with Begin, and the tool in a full-screen modal with Close. Tasks are done in order, there is no done button, and participation finishes after the last required task; coming back lands on the first unfinished task. Upgrading: no action needed.
* Changed - Data donation: "Continue, I'm done" in the task list shows only when the participant has an end-of-workflow URL. Without one, the done screen says "Thank you for your participation. You can now close this page." Back on the done screen shows exactly when the task list showed the done button. For a SaaS: `Assignment.RuntimeConfig` has `done_button_requires_redirect?` (default `false`). Upgrading: no action needed.
* Changed - Next: with sign-in codes on (`otp`), Home's "Sign up" leads to the email code page, and the password sign-up page (`/user/signup/:user_type`) redirects there, keeping a Panl or pool join as the return path. For a SaaS: the new optional `sign_up_page/2` callback of `Mica.SaaS` (default `nil`, the password page). Upgrading: no action needed.
* Added - Next: when an advert is live but its study isn't published, its Settings tab says so with a "Publish your study" button, and its card on the project page shows "Visible in Pool – study not published". Upgrading: no action needed.
* Fixed - Keyboard focus is visible on menu items and buttons (`:focus-visible`), and only for keyboard focus. Upgrading: no action needed.
* Fixed - Admin, Accounts: Verify/Unverify and Activate/Deactivate switch right after the click, without a reload. Upgrading: no action needed.
* Fixed - Consent revisions and signatures load oldest first, and an agreement's signature is the one on the latest revision the user signed; before, a researcher who signed a preview, changed the text and signed again could be asked for consent again. Upgrading: no action needed.
* Changed - Mica: the SaaS composition is read at runtime (`config :mica, saas:`), cached, and checked by `Mica.SaaS.validate!/0` at boot, so a broken composition stops the boot instead of failing later; grants are merged at boot, notify channels are a runtime type, `Repo.orphan?/2` scans the schemas of every application in the composition, and Next and Self have their own web modules (`NextWeb`, `MicaSaasWeb`). Mica code builds paths with `~m`, which each SaaS checks against its router. For a SaaS: `Mica.System.grants/0` returns data instead of quoted code; `Mica.SaaS.put_composition/1` is the one test hook for the composition. Upgrading: no action needed.
* Changed - Dependency updates, among them Assent 0.4.0. Upgrading: no action needed.

## \#35 2026-11-11

* Changed - Mica: the OTP app `:core` is now `:mica`. Mica's modules are `Mica.*` and `MicaWeb.*` (before `Core.*` and `CoreWeb.*`), Next's own systems (such as Graphite, Paper and Zircon) are `Next.Systems.*`, and the Self reference SaaS is `MicaSaas`. The release and its binary `bin/core`, the environment variables, the cookie names (so nobody is signed out) and `BUNDLE=self` are unchanged. A migration rewrites the module names stored in `oban_jobs.worker` and `authentication_entity.identifier`. AppSignal action names follow the modules (`CoreWeb.*` → `MicaWeb.*`, Next's `Systems.*` → `Next.Systems.*`). Upgrading: call `Mica.Release.migrate/0` and `Mica.Release.seed/0` instead of `Core.Release`, use `Mica.*` in `bin/core rpc` and `eval` snippets, and update AppSignal dashboards and alerts that filter on the old names.
* Added - `bin/core eval "Mica.RuntimeConfig.Check.run()"` checks a release's runtime config without starting the app or connecting to the database: it evaluates `runtime.exs`, then checks `SECRET_KEY_BASE`, `DATABASE_URL`, the `DB_CA_PATH` file, the Oban config, the rate quotas and the old donation folders in `UPLOAD_PATH`. It prints names, never values, and exits 1 on a problem. `core/scripts/env_names.exs` compares the environment names two deployments set. Upgrading: no action needed; a deploy can run the check before it switches to a release.
* Changed - Request parameters, session data and crash connection data are no longer sent to AppSignal. The app refuses to start when `APPSIGNAL_SEND_PARAMS` or `APPSIGNAL_SEND_SESSION_DATA` is set to anything other than `false`. Upgrading: leave both unset, or set them to `false`.
* Changed - Affiliate callback and redirect URLs and Yoda endpoint URLs must be `https` addresses on port 443 that resolve to public addresses, and an Azure account name may only hold letters and digits. Requests go to the address that was checked and don't follow redirects. Affiliate logs carry the callback host, the error kind and the names of refused parameters, not their values. Upgrading: no action needed; a saved URL that doesn't meet this is refused when a request is sent.
* Fixed - With several admin email patterns in `APP_ADMINS`, an address must match one pattern as a whole. Before, it was enough to start like the first pattern or end like the last. Upgrading: no action needed.
* Changed - Oban 2.24: a migration upgrades the Oban tables to schema 14 (the `suspended` job state). Upgrading: run the migrations, as with every release; without it, unique jobs such as donation deliveries can't be scheduled.
* Added - Next: announcements to creators, behind the `announcements` flag. Admins list, compose and edit announcements in the Admin Announcements tab, choose the audience and publish them as To-dos; high-priority ones are also emailed once. Desktop shows the newest received announcements as cards above Recent items, with View all for the full list. Editing a published announcement doesn't send it again or reset its read state. Upgrading: no action needed; add `announcements` to `ENABLED_APP_FEATURES` to turn it on.
* Added - Next: JSON endpoints for the native app's Account page, on the signed-in session: read and save the profile, upload a photo, sign out, and the visible Account tabs. Upgrading: no action needed.
* Changed - Rich-text (Trix) fields are cleaned by one shared cleaner on save and on display. A new or edited text may be at most 2 MB; older, longer texts still display in full. Upgrading: no action needed.
* Fixed - Yoda: only a 2xx answer counts as a delivered donation; any other answer keeps the delivery for a retry. Upgrading: no action needed.
* Fixed - Next: the contribution banner on Home opens the outcome page of an accepted or declined contribution. An affiliate entry with a malformed `p` gets a 403 instead of an error page. Upgrading: no action needed.
* Changed - Buttons render with Prism 0.4.0's button. Upgrading: no action needed.
* Changed - The images built from the root `Dockerfile` and `core/Dockerfile` install the OS CA certificates. Upgrading: if you build your own image, use the updated Dockerfiles.
* Changed - Dependency updates. Upgrading: no action needed.
* Added - Component storybook (`phoenix_storybook`): Pixel components at `/admin/storybook`, Next components at `/admin/storybook-next`, with docs, variations and a playground per component. Only admins can open it, and only while the `:storybook` feature is on; prod never turns it on. `mix storybook.stories` writes a story for every function component that lacks one, and CI fails (`mix storybook.check`) when one is missing. Upgrading: add `storybook` to `ENABLED_APP_FEATURES` on environments that should serve it.
* Removed - The admin typography page (`/admin/typography`), now the Typography page in the storybook, and the dev-only `/component_test` page.
* Added - Mica: the BFF for the native apps. `GET /bff/page/:page` answers `{"blocks": [...]}` for a page of the mica-bff spec, for the signed-in user (401 when signed out, 404 for a page the spec doesn't list or no system serves). The first page is `home`: the user's To-dos as `card` blocks, in the To-do page's order and in the user's language. The app sends the spec version it implements in the `x-bff-spec` header; it is logged for now. For a SaaS: a system serves BFF pages through the new `Mica.System` callback `bff_pages/0` (page name to a `Systems.BFF.Page` module), and `Systems.BFF.Blocks` holds the block modules and `pages/0`, generated at compile time by the `mica_bff` dependency. Upgrading: no action needed.
* Fixed - On the email sign-in code page (`/user/auth/identify`, also in Self) and the code entry page (`/user/auth/verify`), submitting keeps the field focused, so a phone's on-screen keyboard stays up, and a message already under the field stays in its place. Before, the keyboard dropped and came back on every submit, and after "too many codes" the message briefly disappeared, so the field and the "Continue" button jumped. For a SaaS: the new LiveView hook `SubmitInPlace` sends a form's `phx-submit` event without LiveView's blur and readonly lock. Upgrading: no action needed.
* Changed - To-dos are ordered by priority, then newest first: the highlighted To-do on Home, Projects and Desktop is the one with the highest priority, and the To-do page (at most 10) shows the highest priorities first. Before, the order was arbitrary. Existing To-dos get the normal priority, so among them the newest comes first. For a SaaS: `NextAction.Public.create_next_action/3` takes an optional `priority:` (`:high`, `:normal` or `:low`; default `:normal`). Creating an existing next action again changes its priority only when `priority:` is given; leave the option out instead of passing `nil`, which is refused. Upgrading: no action needed.
* Added - Next: the announcement page (`/announcement/<id>`, only while the `announcements` flag is on): title, publication date and the body, with links opening in a new tab. Only users who received a published announcement can open it; others get not-found. Opening it marks it read (once) and clears its To-do. Upgrading: no action needed.
* Added - Next: the base of announcements to creators, behind the new `announcements` flag (off by default; nothing users see yet). New tables `announcement` and `announcement_recipient`. Upgrading: no action needed; the migration runs on deploy.

## \#34 2026-11-04

* Changed - Dependency updates. Upgrading: no action needed.
* Added - Next: sign-in calls for the native app, so the app can ask for the email address and then the sign-in code on its own screen. Upgrading: no action needed.
* Fixed - Sign-in codes match the email address however it is capitalised. A code requested just before the upgrade for an address typed with capitals can't be used afterwards; request a new one. Upgrading: no action needed.
* Added - Optional settings for sign-in codes: `AUTH_CODE_LIMITS` replaces default limits for sign-in codes, and `TRUSTED_PROXIES` lists the proxies in front of the app. See `core/mica_saas/README.md` for both. A new table keeps the request counters. Upgrading: run the migrations, as with every release; without these settings the defaults apply.
* Changed - Background job queues and schedules are defined per system instead of in the config files. `ENABLED_OBAN_PLUGINS` and `FELDSPAR_CLEANUP_SCHEDULE` still apply as before. Upgrading: no action needed.
* Changed - A feature flag that no setting turns on is now off; before, a flag missing from the config was on. For Self this turns `centerdata_sign_in`, `leaderboard` and `onyx` off by default, and turns `otp` on. Upgrading: to keep one of these flags on, add it to `ENABLED_APP_FEATURES`. Next's own flags are unchanged.
* Fixed - Donations that arrive in the same millisecond each keep their own content. Before, they shared a temporary file, so the last one overwrote the others and every one of them was delivered with that content under its own key; a Feldspar app that donates a trial and its result (or a result and its summary) at once lost one of them. Upgrading: no action needed.
* Added - Next: the native app can sign in with an identity provider (Google, SURFconext, Centerdata) in the system sign-in sheet. The sheet starts at `/user/auth/native/provider/<provider>` with a code challenge; when that provider's sign-in ends, Core sends the sheet to `/user/auth/native/callback` with a one-time token (or an error) instead of signing in there, and the app redeems the token with its code verifier at `POST /user/auth/native/redeem`, which starts the app's session. The apple-app-site-association lists the apps under `webcredentials`. While a sheet start for a provider is pending in a browser (10 minutes, or until a flow of that provider ends), that provider's sign-in in the same browser also goes to the native callback; other sign-ins, and the web sign-in with identity providers in browsers without a pending start, are unchanged. For a SaaS: the new optional `sign_in_handoffs/0` callback of `Core.System` lists `Systems.Account.SignInHandoff` modules, which may end an identity-provider sign-in instead of the site, and `Account.Public` has single-use tokens (`generate_one_time_token/2`, `take_one_time_token/3`). Upgrading: no action needed.
* Fixed - The mock sign-in reset (`/user/auth/mock/reset`, only where the mock provider is on) goes to the mock sign-in page (`/auth/mock`). Before, it went to `/user/auth/mock`, which only Next serves (as its "Sign in with Mock" page), so in Self it ended on "Page not found". Upgrading: no action needed.
* Fixed - On the email sign-in code page (`/user/auth/identify`, also in Self), an error message under the email field is shown in full and pushes the "Continue" button down. Before, a message longer than one line ran behind the button. This page and the code entry page (`/user/auth/verify`) now use the same spacing as the other sign-in forms (password sign-in, sign-up, reset password): 24px between the field and the button, and with an error 8px above the message and 24px below it. Upgrading: no action needed.
* Changed - Next: with email sign-in codes on (`otp`), "Sign in" in the menu, pages that need a signed-in user and signing out on the web go to the email code page (`/user/auth/identify`) instead of the password page. While password sign-in is on (`password_sign_in`), the code page links to the password page ("Sign in with password"), which keeps working. Pages participants open (a study's task and landing pages, task callbacks, pool join, onboarding, landing and marketplace pages, lab pages) and study invitation links go to the participant code page (`/user/auth/identify/participant`) with the return path, so a new email address there gets a participant account. With `otp` off nothing changes. A SaaS sets where signed-out users go with the new optional `sign_in_page/0` and `member_sign_in_page/1` callbacks of `Core.SaaS` (default `/user/signin`, as before); routes participants open use the new `require_authenticated_member` plug. Upgrading: no action needed.
* Fixed - Deliveries to Yoda and Azure put the donation file name in the upload URL as one percent-encoded path segment, so names with spaces, `?`, `#` or `%` arrive intact; a `/` or `\` in the name becomes `_` there, so the file stays in the endpoint's folder. Built-in storage keeps its file names as before. A donation whose key, task or group is not plain text or a number, or contains a control character (such as a line break), is refused with 400. Upgrading: no action needed.
* Fixed - When the payment provider refuses a pay-in, the payment form closes with an error, and "Pay to add participants" opens it again with the study's current settings, so the researcher can retry. Before, pressing "Confirm" again in the same form crashed the page. A save that conflicts with a newer change to the same record now returns an error instead of crashing. Upgrading: no action needed.
* Fixed - In the root `Dockerfile`, a failed download of a precompiled NIF no longer gets cached as a passing build step. Upgrading: if you build your own image from the root `Dockerfile`, use the updated one.
* Added - Local development: `HTTP_PORT` sets the port of the development server (default 4000), even when `config/dev.secret.exs` sets one; links in pages and emails, the sent-email viewer and the Google sign-in callback follow it, and `APP_DOMAIN` still sets the app's base URL; `OPEN_SENT_EMAILS=false` stops sent emails opening in the browser. See `guides/development_setup.md`.

## \#33 2026-10-28

* Fixed - Building the Fly image no longer fails to download vix's precompiled NIF and the tailwind binary from GitHub, whose release redirects can exceed the response-header limit of recent OTP 27 patch releases.
* Fixed - Feldspar app uploads on the local filesystem (no S3) refuse a zip with an entry that resolves outside the app's own folder, such as `../other/file`, or whose entry names differ between the zip's index and its file headers, instead of extracting it. The upload form then shows "The selected file is not a valid app zip", also for a file that isn't a zip or a zip that can't be extracted, instead of failing without a message. Upgrading: no action needed.
* Changed - `RATE_QUOTAS` now only replaces the default rate limits of the services it lists; every other service keeps the default its system declares (`rate_quotas/0`) (before, it replaced all defaults, and services it left out had no limit). A release without `RATE_QUOTAS` (such as the Fly deployments and Self) had no rate limits at all; it now gets every default: sign-up, recruitment links, storage export, email sign-in code requests (3 per minute per email address) and provider reconciliation. A release with `RATE_QUOTAS` now also keeps the defaults of the services it doesn't list, such as the email sign-in code limit. The defaults for storage exports, sign-ups and recruitment links match the production values. The Feldspar donate and log API has no default limit, as before. Upgrading: no action needed; an installation that relied on a service being unlimited sets a higher limit for it in `RATE_QUOTAS`.
* Fixed - A study's preview link (`/a/<id>?p=preview`) only opens the study for people who can edit it. Anyone else sees the "not available" page, also while the study is online; `preview` is no longer accepted as a participant id.
* Security - The study setup export only includes assets from the installation's own content storage; any other asset URL is skipped and listed in `export-warnings.json`. The study settings and manual page forms only save the fields they show, so image URLs can't be set from the browser; images are set through their uploaders only. Upgrading: no action needed.
* Changed - Elixir 1.19.6 in development, CI, the Fly image and the release image (was 1.18.4, and 1.17.0 in CI). OTP stays 27 on Fly and in CI, and 28 in the release image.
* Changed - The zip exports (study setup and storage) use packmatic 2.1 from Hex instead of a pinned fork of 1.2: correct Zip64 offsets for large archives and UTF-8 download file names. Downloads into the zip don't follow redirects; an empty file is included as an empty file, and an asset that answers with an error is left out of the study setup export and listed in `export-warnings.json`, as is an asset larger than the upload limit.
* Security - Built-in storage on the local filesystem (no `STORAGE_S3_PREFIX`) keeps donations in `STORAGE_PATH` (default: a `storage` folder next to `UPLOAD_PATH`) instead of `UPLOAD_PATH`, which is served without authentication. Upgrading: the app refuses to start while `UPLOAD_PATH` still holds endpoint folders (`project_node=<id>`, or `assignment=<id>` from mid-2024 and earlier); the error lists them and gives the `mv` commands that move them to `STORAGE_PATH`. Installations on S3 storage are not affected.
* Security - Built-in storage on S3 (`STORAGE_S3_PREFIX` set) must keep donations in a private bucket, separate from the public bucket for content and Feldspar apps. Objects in `PUBLIC_S3_BUCKET` are readable by anyone who knows their URL, and the old setup docs used one bucket for both. Upgrading: the app refuses to start when `AWS_S3_BUCKET` equals `PUBLIC_S3_BUCKET`. Create a separate private bucket, move the existing `storage/` objects (the `STORAGE_S3_PREFIX` folder) there, and set `AWS_S3_BUCKET` to it; the app's access key needs read and write access to both buckets. Installations on the local filesystem are not affected.

## \#32.1 2026-10-23

* Fixed - Data donation: a donation is only accepted for the signed-in user's own participation in that study, and the donation context keys stay strings
* Fixed - Study page: consent, task data and files are stored under the participant id this study uses

## \#32 2026-10-22

* Changed - Signed-out visitors who open a study invitation land on the participant sign-in page, and a wrong or expired code keeps them on that path back to the study (behind `:otp`)
* Changed - Native app: the assignment page fits the viewport, and other app pages scroll as one page
* Changed - Code moved into `core/mica`, `core/next` and `core/mica_saas` (Nova migration), with a CI boundary check; no intended functional change. Self-hosters building their own image need the updated root `Dockerfile`
* Removed - Banking, which was unused; its `money_manager_transaction_marker` table stays behind under the deferred-drop pattern
* Fixed - PDF viewer: pages no longer appear out of order or duplicated after resizing, and documents keep their own fonts
* Fixed - Owners can preview an unpublished study
* Security - The shared service login key was removed from the repository's docs and scripts. Service login still reads it from `SERVICE_LOGIN_KEY` and stays off (503) when that is unset
* Security - Includes the 31.1 storage export access check

## \#31.1 2026-10-19

* Security - Storage export now checks endpoint access before streaming. `GET /storage/endpoint/:id/export` previously streamed a storage endpoint's full donation archive to any signed-in user without verifying rights on that endpoint; it now returns 403 unless the user may access the endpoint (the same check the endpoint content page uses). The Graphite submissions export (`GET /graphite/:id/export/submissions`) had the same gap and received the same check. Self-hosters using built-in (S3-backed) storage should upgrade. Also fixes a crash exporting an endpoint that is not part of a project.

## \#29 2026-09-02

* Added - Identity-provider account transfer: users can move an existing account to a different sign-in provider without losing access
* Changed - Authentication code consolidated under `Systems.Account.Auth`, with Apple, email, Google, Mock and SURFconext providers using the shared model
* Fixed - Declining a contribution reliably reopens its assignment spot
* Fixed - OPP pay-out references are capped at the provider limit, provider validation errors are classified correctly, and missing withdrawals return 404 instead of a misleading phone-number error
* Fixed - Homepage video shows its thumbnail while loading, and Manual task launch no longer loads all tools unnecessarily

## \#28 2026-08-24

* Added - Contributions replace the pay-out modal: participation now owns the completed/accepted/rejected lifecycle, with a Contributions tab (Pending / Confirmed / Declined) and a next-best-action for owners; declining reopens the assignment spot and the participant is notified of the outcome
* Added - Participant pay-outs verified through iDEAL bank verification, with an Uitbetalingen tab showing verification status and pay-out history
* Added - Provider-to-local reconciliation detects orphaned pay-ins, pay-outs and merchants; a stranded pay-out is resumed rather than restarted, either by the participant via a retry button or by the reconciler as a backstop
* Added - Donation flow for participants (behind `:opp_phase_3`, off in prod)
* Added - Pool-scoped join flow with reworked onboarding and pool branding on the join screen, plus a Pool Admin page reachable from the org's Pools tab
* Added - Any user can be an org member or admin, and orgs show which pools they are linked to
* Added - Linking an existing account when signing in through an identity provider
* Changed - Desktop layout gained side padding, a 1536px max content width and a paper-sheet background
* Changed - Budget folded into Fund; ten components migrated off Fabric to LiveNest
* Removed - The old notification inbox and its unused push and mail handlers (APNS, WebPush); the tables stay behind under the deferred-drop pattern
* Fixed - Money-flow hardening: fund balance is read under a row lock, non-positive rewards are rejected, pay-outs no longer sum across currencies, and an unset payment provider refuses to boot instead of silently defaulting
* Fixed - Marketplace and participant home made mobile-friendly; promotion apply routes through the pool join flow, and a full study shows a "study is full" page instead of an error

## \#27 2026-06-24

* Added - OTP email-first authentication (behind `:otp` flag, off in prod): single email field at /user/auth, 6-digit code page, then routed through terms & privacy on first sign-up; SurfConext / Google domains still hand off to their SSO providers from the same entry point
* Added - Hourly cron prunes expired OTP codes so the auth_codes table stays bounded
* Added - Budget capacity (SF-OPP-08): paid-slot adverts switch to a disabled "Fully booked" state once the budget is exhausted; returning participants can still re-enter assignments they had already joined
* Added - OPP reconciliation worker (SF-OPP-02): periodic background job re-syncs OPP payment state against internal records, isolating per-item failures
* Fixed - SurfConext signup auto-activates new accounts (`confirmed_at`) but no longer auto-marks them as Verified — verification stays a manual admin step
* Fixed - Filing a support ticket as a fresh creator (no profile / no features) crashed /support/ticket and /support/ticket/:id; the user's email now stands in for the missing name + avatar
* Fixed - Close-ticket button border colour now matches its red text instead of the default blue outline
* Fixed - Data Donation file upload broke (reconnect loop) when a workflow had more than one task

## \#26 2026-06-17

* Added - Participant pay-out request (UC-OPP-06): "Uitbetalen" button on the home rewards card opens a handoff modal, then routes through the OPP withdrawal flow (pay-in via the platform merchant, withdrawal backed by a platform→participant charge); home rewards card refreshes reactively as the payout transitions
* Added - OTP authentication backend (dormant until UI lands): 6-digit code, 10-minute TTL, 5-attempt cap, rate-limited to 3 requests/minute per email
* Changed - Pay-out concurrency hardened: a second tab/device firing pay-out loses the race and rolls back instead of double-charging
* Changed - Home rewards card keeps showing locked funds while a pay-out is in flight; "Being paid out" line removed
* Fixed - "Participants waiting for pay out" banner intermittently hid pending money for participants with more than one task

## \#25.1 2026-06-14

* Fixed - Affiliate URLs with `?p=null` or `?p=undefined` now return 403 instead of silently creating ghost affiliate users (came from external panels coercing an empty JS variable to the string "null")
* Fixed - 403 page and other status pages showed raw msgids ("page.title" / "403.body") instead of translated text on DE / ES / IT / LT / RO

## \#25 2026-06-10

* Fixed - "Participants waiting for pay out" banner on the Participants tab was lost in the milestone 23 refactor; restored with correct copy
* Fixed - Pay-out modal translations (payout.*) were wiped in the SURFconext-auth merge; EN and NL strings restored
* Added - Pay-out Overview tab now shows a list of completed payouts instead of the "coming soon" placeholder
* Changed - Updated PaNL onboarding copy

## \#24 Unreleased

* Changed - SURFconext userinfo (name, email, affiliation) is now stored as a raw JSON map; individual parsed columns removed from the database
* Fixed - Auth signup page (/user/auth/:provider) had no side margins on mobile
* Fixed - Sign-in button incorrectly appeared in the navbar on dedicated provider auth pages
* Fixed - Org member/owner list crashed when an auth principal had no linked user (orphaned principals are now silently skipped)
* Added - SURFconext-based authentication for creators: a provider-agnostic signup page at /user/auth/:provider (SURFconext, Google, Apple, and a new Mock provider for dev/test); name, logo, and auth path are derived from the provider key
* Added - Terms-and-privacy onboarding step shown to first-time SSO users; folds into the existing /user/onboarding flow
* Added - Mock auth provider for local/dev/test environments only, with a /user/auth/mock/reset utility for clean test runs
* Added - Researcher reward approval flow on the Participants tab: Pay-out modal with Waiting + Overview tabs, per-row decline with rejection reason, bulk "Pay out all"
* Added - Reward state machine (reserved → approved/rejected) with compare-and-swap transitions to prevent double-apply under concurrency
* Added - Pay-out NextAction CTA on the home page for researchers with pending approvals
* Added - Rewards summary card on the participant home page
* Changed - Auth provider routes standardised to /auth/:provider and /auth/:provider/callback (SURFconext IdP dashboard updated to match)
* Changed - SSO users are activated when they accept the terms-and-privacy onboarding step (sets confirmed_at) rather than being auto-activated on registration
* Fixed - Free studies were excluded from the marketplace visibility check on milestone 23 — now treated as visible

## \#23 2026-05-22

* Added - Organisations: org owner role, admin pages per org, owners modal, archive modal, org node/admin views, members search & filter
* Added - Onboarding journey nested under /user/onboarding/*: await-confirmation, confirm-token, post-signup activation
* Added - Paid participant slots block on the Participants tab: subject count + reward, budget transactions, "Pay to add participants" button, payment-resume flow
* Added - mix e2e task with Playwright + per-environment feature-flag-driven setup
* Added - Live refresh of NextAction banners on Desktop and Admin Organisations
* Changed - Locale rule simplified to a single check: signed-in researchers see English, everyone else (signed-in participants + anonymous visitors) follows their browser language. Removes the previous per-role / per-path patchwork.
* Changed - Confirmation email link URL moved to /user/onboarding/confirm/...
* Changed - The Participants tab no longer has a separate post-launch view; pre-launch shows only the recruit URL, post-launch adds the advert + pay-for-slots panels (driven by template flags)
* Changed - Privacy / terms acceptance is now a step of the onboarding flow instead of a separate page
* Changed - Org owners are granted the :admin role; /org/node/{id} authorises per-org rather than via a global :admin
* Fixed - Activation, sign-in and profile pages had no mobile side-margins
* Fixed - /user/profile and other authenticated pages rendered in English even with the browser set to a different language
* Fixed - Confirmation, password-reset and other transactional emails were not being delivered from Fly environments (Mailgun adapter pointed at the wrong domain)
* Fixed - Profile tab and Panl tab on /user/profile had inconsistent top margins
* Fixed - First pay-in skipping the paid path due to stale BudgetForm assignment
* Fixed - NextAction-banner staying visible on Desktop after an admin role was revoked
* Fixed - /org/node/{id} remained accessible to ex-admins after their role was revoked
* Fixed - "Add domain members" action could be triggered by stale LiveView sessions whose owner role had been revoked
* Fixed - Translations across LT / DE / ES / IT / RO for sign-in, sign-up, password-reset, onboarding, SURFconext, SSO errors, helpdesk form, "Complete your profile" prompt, and the post-signup success flash
* Fixed - "Reward is set to …" line on the Participants tab only shows once at least one transaction exists; empty-state copy rephrased

## \#22.2 2026-05-07

* Added - Recruit URL (/r/:code) for organic participant recruitment with rate limiting (5/min/IP)
* Added - Recruit participants panel in CMS for questionnaire studies
* Added - /api/e2e/features endpoint for E2E feature flag introspection
* Changed - Policy URLs (terms/privacy) moved to compile-time config
* Fixed - Privacy and terms link translations being removed by gettext extract

## \#22.1 2026-04-23

* Fixed - Panl capitalization normalized across all translations
* Changed - Dutch copy from formal (u/uw) to informal (je/jouw)
* Added - Terms and privacy link translations for sign-up page

## \#22 2026-04-17

* Added - Panl pre-launch email capture flow for participant onboarding
* Added - Email validation via UserCheck API (disposable, role account, MX checks)
* Added - AppSignal custom metrics for Feldspar donate and log endpoints
* Added - Pool and Affiliate filters on admin users page
* Added - Idempotent seed infrastructure for deploy environments
* Changed - Questionnaire opens in same tab instead of new tab (fixes mobile popup blocker)
* Changed - Panl post-launch features gated behind separate feature flag
* Fixed - Modal navigation buttons leaking between workflow steps
* Fixed - x_square.svg platform logo missing
* Fixed - Admin user page performance for large user counts

## \#21 2026-02-28

* Fixed - Google Sign In callback to show error message instead of 500
* Fixed - SSO duplicate email handling across all providers
* Fixed - OAuth2 missing session state handling in SSO callbacks
* Fixed - Race condition in workflow item deletion causing StaleEntryError
* Fixed - File upload controller to handle invalid filenames and missing files
* Fixed - GreenLight authorization NoResultsError
* Fixed - Show 404 for deleted assignments instead of Access Denied
* Fixed - CaseClauseError in NodePageEmptyDataView for Ecto.Multi errors
* Fixed - Invalidate participant URL when data donation item is deleted
* Fixed - Trix editor disconnect when modal appears
* Fixed - Double spacing issue in tabbed navigation
* Added - Onboard-first signup flow for PaNL participants
* Added - Auto-confirmation for affiliate users
* Added - Panl feature flags to guard PaNL-specific functionality
* Added - Profile menu visibility for unconfirmed internal users
* Added - Missing translations for sign up screen terms and privacy
* Added - WaitGroup to ensure data donations complete before exit
* Added - Feldspar client debug logging for production visibility
* Added - Fly.io deployment infrastructure
* Added - Staging option for Fly.io deployment workflow
* Changed - Branding from "Eyra" to "Next" in terms/privacy agreement text
* Changed - Improved Feldspar controller logging with uploadContext

## \#20.3 2026-02-12

* Fixed - Race condition in affiliate user creation
* Fixed - Race condition in crew member and role assignment creation
* Added - Service login API endpoint with SERVICE_LOGIN_KEY security
* Added - E2E tests (Playwright) and load tests (Artillery) infrastructure
* Added - Fly.io deployment infrastructure with auto-suspend support
* Added - JSON error responses for API endpoints
* Changed - Increase HTTP body limit from 200MB to 210MB for data donations

## \#20.2 2026-01-27

* Fixed - FunctionClauseError in embedded LiveViews for flash messages
* Fixed - File upload controller to handle invalid filenames and missing files
* Fixed - Ecto.NoResultsError in GreenLight authorization context
* Fixed - BadMapError in UserState when parsing conflicting paths
* Fixed - Files donated without participant identifier due to timing bug
* Fixed - Panel info retrieval for external panel participant IDs
* Changed - Update Prism UI to 0.1.5 with spinner centering fix

## \#20 2026-01-14

* Added - Romanian (RO) and Lithuanian (LT) language support
* Changed - Font from Finador to Nunito / Nunito Sans
* Added - Prism UI framework integration
* Changed - Restructured icons and logos folders

## \#19 2026-01-03

* Added - Privacy policy acceptance with clickable links during signup (Next platform)
* Added - UserState framework for managing client-side state (timezone, language)
* Added - LiveContext framework for passing context through LiveView hierarchy
* Added - Custom end-of-workflow screen text for panel integration
* Added - Hide Panl tab for non-Panl participants
* Added - State machine support in Crew Page
* Added - Multi-language translations (EN, NL, DE, ES, IT) for panel integration workflow
* Changed - Complete refactor of CrewPage hierarchy to LiveNest
* Changed - Improved participant copy and translations
* Changed - Updated modal view component
* Changed - Enhanced toolbar component

## \#18 2025-10-22

* Added: Annotation Recipes (WIP)
* Added:Ontology + Annotation + Criteria Live View (WIP)
* Added: support for LiveView tabs
* Added: Base LiveNest integration including LiveNest Modals
* Added: Core.Seeder module
* Added: git worktree scripts
* Added: Connected Criteria Library items to Annotation/Ontology data
* Added: Draft version of the Annotation/Ontology systems with a simple Onyx Browser
* Added: Add banner to prompt participant to fill in characteristics
* Added: Panl onboarding flow: add participants to Panl from sign-up/in
* Added: Panl onboarding flow: implement add_to_panl functionality for google signin
* Added: Logged in landing page with available advertisements
* Added: tab-bar to the profile page
* Added: Show privacy policy agreement checkbox based on add_to_panl parameter
* Added: Support for test IDs to improve end-to-end testing
* Changed: Improved error handling stream setup in Content.LocalFS and Content.S3
* Changed: Fix search logic from OR to AND across all ViewBuilders
* Changed: Refactor Zircon system with enhanced Annotation/Ontology integration
* Changed: Update sorting and preloading for Annotation/Ontology systems

## \#17.1 2025-10-15

* Fixed: High CPU usage when viewing PDF

## \#17 2025-10-01

* Fixed: PDF viewer no longer refreshes when pressing Done button
* Fixed: Changing number of participants no longer causes page refresh
* Fixed: Helpdesk form type switching no longer causes immediate submit
* Fixed: Cannot change Next profile picture
* Removed: Alpine.js completely removed from codebase
* Updated: Phoenix LiveView to 1.1.11
* Updated: Major dependency updates for improved stability
* Updated: Moved number of participants and participant language to participant tab

## \#16.1 2025-06-25

* Fixed: Export progress report pre-affiliate participant links
* Fixed: Rendering pre-affiliate participant links on pre-affiliate Data Donation assignments

## \#16 2025-06-18

* Added: Affiliate system for panel company integration
* Added: Support for end-of-flow redirect to Affiliates
* Added: Support for sending events to Affiliates
* Added: Integration tab in Assignment CMS for data donations (using Affiliate system)
* Added: Participant tab in Assignment CMS for data donations (using Affiliate system)
* Added Spanish to Assignment settings
* Fixed: Several issues on the Landing Page
* Fixed: Flaky tests due to strange on_mount error
* Security: Bump Erlang/OTP due to security risk

## \#15.2 2025-05-31

* Fixed: Realtime updates interfering participant flows
* Added: Support for sending realtime updates to pages targeted to specific users

## \#15.1 2025-05-08

* Fixed: When a participant returns from a questionnaire back to Next, a popup is shown and the participant must click  'close'.

## \#15 2025-05-07

* Changed: Next Landing page
* Fixed: Account activated successfully message low contrast
* Added: Manual builder to workflow library for Panl studies

## \#14 2025-04-26

* Fixed: Next compatability with feldspar version 4 (loading issue)

## \#13 2025-04-25

* Changed: Refinement of the instruction manual builder based on feedback
* Fixed: Mobile friendly header title for participant flow

## \#12 2025-04-19

* Maintenance release

## \#11 2025-04-09

* Added: Participant Task List Mobile
* Changed: Participant Task List Desktop replaced Master-Detail with Task List centered view just like Mobile.

## \#10 2025-03-26

* Added: Manual Participant Mobile (Beta)
* Fixed: Breadcrumbs on project page

## \#9 2025-03-19

* Added: Manual Researcher CMS (Beta)
* Added: Manual Participant Desktop (Beta)

## \#8 2025-02-28

* Fixed: PDF not readable on mobile device
* Added: Support for Italian in assignments (participants)
* Changed: Use of authorization module to speed up compile time
* Added: Ask for permission before removing yourself from a project
* Added: Overview and Files tab in project. The Files tab replaces the data card.
* Changed: Auto-connect Next storage
* Changed: Updated German copy data donation participant flow

## \#7.1 2025-01-09

* Fixed: Resolved an issue where Feldspar apps were not preloaded in certain edge cases, resulting in excessive user wait times.
* Added: Support for multiple modal views, including background preloading for improved performance.

## \#7 2025-01-07

* Changed: Bump erlang to 27.1.2
* Changed: Bump elixir to 1.17.0
* Fixed: Support for running the app locally in Docker
* Changed: Github release workflow uses Docker
* Changed: Using Debian on production
* Added: Support for sending logging to AppSignal

## \#6.2 2024-11-28

* Added: AppSignal support
* Added: Support for Onyx RIS upload (behind feature flag)

## \#6.2 2024-11-28

* Added: AppSignal support

## \#6.1 2024-11-19

* Fixed: Memory issues by temporary removing Sentry support

## \#6 2024-11-15

* Added: Support for activating assignment embedded mode by url query param.
* Changed: Prevent the tool modal view from closing during assignment when in embedded mode with a single task.

## \#5 2024-11-11

* Fixed: Add/Remove people working on a project.

## \#4 2024-11-06

* Added: Open links in new tab.
* Added: Manually activate user account (Admin feature)  .
* Changed: Improve closing of PDF reader.

## \#3 2024-10-24

* Added: Sentry support for crash management
* Added: Snapchat support for assignment tasks
* Added: Confirmation dialog when skipping content pages or consent pages in assignment configuration.

## \#2 2024-10-04

* Added: Possibility to close assignment tasks before completion.
* Added: Project breadcrumbs for easy navigation and hierarchy overview.
* Changed: Format of the filenames in Storages. Also no folders used anymore. This has impact on Data Donation studies.
* Changed: Assignment does not have a Storage association anymore. Projects can have one Storage that is shared between all the project items.
* Added: Storage project item (BuiltIn and Yoda)
* Added: Support for German language in assignments

## \#1 2024-06-12

Initial version
