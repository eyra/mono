# `Systems.License.Public`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/license/_public.ex#L1)

Licenses support gives a user, each until an end date: `:publish` and
`:pay_in`. A license counts until the end of its end date in Amsterdam time,
unless support switched it off; after that it is off until support gives it
again. A license until 30 November is on through 30 November 23:59 and off
from 1 December 00:00, Amsterdam time.

Pay-in is behind the `:panl_post_launch` flag: without it, only Publish is
shown, saved or told about.

The user is told about their licenses through notifications
(`License.Notify`), shown as To-dos (`License.NextActions`): when support
gives one or switches one off, from 14 days before its end date, and once its
end date has passed.

# `active?`

Whether `user` has `license` at `now`: given, not switched off, not past its end date.

# `check`

Whether `user`, the person who acts, may do `action` on `target` at `now`.
Every pay-in, publish and advert in a pool asks this, and checks nothing
itself. Returns `{:ok, grounds}`, or `{:error, reasons}` with every
condition that fails, for `License.Reason.text/1`.

`:pay_in`, on `%{pool: pool | nil}`, the pool the study recruits from:
the user is a member of a research institute (`:no_research_institute`),
has the Pay-in license on (`{:no_license, :pay_in}` when never given or
switched off, `{:license_ended, :pay_in}` past its end date) and, with a
pool, is on that pool's researcher list (`{:not_on_researcher_list, pool}`).
The grounds are what the pay-in rests on: `%{license: License.Model,
membership: Org.MembershipModel}`, the oldest current research-institute
membership.

`:publish`, on any target, for a study, an advert's own publish and a
leaderboard: the user has the Publish license on (`{:no_license, :publish}`,
`{:license_ended, :publish}`). Membership of a research institute and a
place on a pool's list aren't needed. The grounds are `%{license:
License.Model}`.

`:advert_online`, on `%{pool: pool}`, the pool of the advert's submission:
the advert's own publish, so the Publish license as for `:publish`, and a
place on that pool's researcher list (`{:not_on_researcher_list, pool}`).
Adverts already online stay online: `Advert.Public.validate_open/1`
doesn't ask. The grounds are `%{license: License.Model}`.

A pool without an organisation has no pool manager who could keep its list
(`Pool.Public.can_manage?/2`), so no one gets on it: for both `:pay_in`
and `:advert_online` it refuses with `{:no_pool_manager, pool}`, whose
text points to support instead.

# `end_date`

The end date of a license given on `today` for `period`.

# `format_date`

A license date as support and the user read it: `26 Nov 2026`.

# `get_current`

The newest record of `user`'s `license`, its current state, or `nil` when never given.

# `grant`

Gives `user` `license` until `valid_until`, recorded as given by `granted_by`
(`nil`: given by no one, such as a seed or the transition). Doesn't check who
gives it; support goes through `save/4`.

# `licenses`

The licenses support gives here: Publish, and Pay-in behind `:panl_post_launch`.

# `list_records`

Every record of `user`'s licenses, newest first.

# `list_user_ids`

The ids of the users who have `license` at `now`.

# `periods`

The periods support picks a license's end date from, besides a custom date.

# `remind`

Reminds each user whose license ends within 14 days, counted in Amsterdam
at `now`, and who wasn't reminded of that end date yet: a To-do that opens
the helpdesk page (`tell_if_current/4`). Every license counts, also one
given by no one (the transition). Run daily by `License.ReminderWorker`;
returns the number of users reminded.

# `save`

Saves the changes support made to `user`'s licenses in the Licenses dialog:
`%{license => {:on, end_date} | :off}`. `{:on, end_date}` gives the license,
or gives it again, until `end_date`, which must lie after today in
Amsterdam; `:off` switches it off when it is on. Each change is recorded with `by` and the time.

Only system admins save licenses: anyone else gets `{:error, :forbidden}`
and nothing changes. A license not in `licenses/0` (Pay-in without
`:panl_post_launch`) is `{:error, {:unknown_license, license}}`, an end date
that isn't after today `{:error, {:end_date_not_in_future, license}}`.

Each license given or switched off is told to `user` by a job inserted in
the same transaction (`License.TellWorker`, `tell_current/3`): it runs once
the save is committed, and not at all when the save is rolled back.

# `tell_current`

Tells `user` how their `license` stands now that `by` changed it: given
until its end date, or switched off (`License.Notify`, shown as a To-do).
Run by `License.TellWorker` after a save. The current record is read under
the license's lock (`with_lock/3`), so of two saves at once the user is told
the newest state; a record already told about isn't told again, so running
it twice tells once.

# `tell_ended`

Tells each user whose license has passed its end date, counted in Amsterdam
at `now`, and who wasn't told yet: a To-do that says which license ended and
opens the helpdesk page. It replaces the reminder (`tell_if_current/4`). A
license support switched off isn't told again. Run daily by
`License.ReminderWorker`; returns the number of users told.

# `tell_if_current`

The daily job's tell: tells `user` `message` (`{:reminder, end_date}` or
`{:ended, end_date}`) about the record `record_id` it read, unless, under the
license's lock, that record is no longer the license's current one, was
switched off, or was told this already. So a license support gives again or
switches off while the job runs keeps the To-do the save told. Returns
`:told` or `:skipped`.

# `today`

The date in Amsterdam at `now`: the day end dates are counted in.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
