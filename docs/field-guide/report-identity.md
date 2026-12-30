# Report pack: identity (field guide)

How to read "used" in the identity and licences reports. Field sources: [data-mapping.md](data-mapping.md).

**The rule.** The last sign-in date is collected and shown, and is never used to decide whether a licence or a service is used. An account can be used for a long time without a fresh interactive sign-in; shared, room and equipment mailboxes and service accounts are never signed in to and are not unused; and a sign-in says nothing about a particular paid service. MGG reports whether the licensed services are used, not what people do: a person may be fully at work in ways Microsoft 365 never sees.

**Inputs.** `Report_ActiveUserDetail_Current` (one row per user: the last activity date of Exchange, OneDrive, SharePoint, Teams), `Report_MailboxUsageDetail_Current`, `Report_TeamsUserActivityDetail_Current`, `Exo_Mailbox_Current` (the recipient type) and `Entra_User_Current`. `Exo_MailboxStatistics_Current` (last user action, last interaction) is a date read from the mailbox itself, a different kind of date: it is shown as `ExchangeStatsLastActivity` and is never the evidence of use, never extends it and is never compared with a report's date (the later of the two is not computed). Only dates are read: never a count of messages, mails, meetings or files.

**Per account** (view `Identity_Activity`, copied as `Licence_Activity`): the date each service recorded use; `LastActivityUtc` (shown "Last recorded use") and `LastActivityService` (shown "Service"); `ActivityAsOfUtc`, the Report Refresh Date of the report that supplied the date; `DaysSinceActivity`, counted to that date and never to today; `ActivityState`:

| State | Meaning |
|---|---|
| Used | Use recorded within `InactiveDays` (90) of the refresh date. |
| No recent use | The newest recorded use is older than that. |
| No use recorded | A collected usage report LISTS the account and shows no use of the services for it: Microsoft looked and found nothing. |
| Not known | Nobody looked: either no usage report is collected (`ActivityReason` "usage reports not collected"), or no report lists the account (`ActivityReason` "not listed in Microsoft's usage reports"; guests and unlicensed accounts mostly). An unknown is never treated as unused: no rule raises a finding on it. `Identity_ActivityStatus.AccountsNotListed` counts them. |
| Not applicable | Shared, room, equipment and scheduling mailboxes (recipient type), and the accounts the operator lists in `ActivityExempt`. Names are not guessed: the setting `BuiltInServiceAccountPatterns` is 0 by default, suggested name rows are in `ActivityExempt.suggestions.txt`. |

**Sentences** name the source and its date: "No use of Exchange, Teams, SharePoint or OneDrive recorded in Microsoft's usage report as of 2026-12-18" (`ActivityNote`).

**Traps.** The usage reports are 2 to 8 days behind. A tenant can hide user names in them (Microsoft 365 admin center, Settings, Org settings, Services, Reports: "Display concealed user, group, and site names in all reports"): the names then match no account, the columns of use stay empty and `Identity_ActivityStatus.Note` says so. The mailbox usage report is requested with period D7; observed: with period D7 the last-activity dates still reach back beyond the period, so the period does not limit them. The per-user usage report lists some guest accounts and not others, and a listed account may carry no date for any service: a listed guest is judged like any account, an unlisted guest is Not known. Acceptance of an invitation is one fact, recorded use another.

**The sign-in date** is a fact about how someone authenticates, not about whether they work, and nothing derived reads it. It is shown only in the look-up and export views (`Identity_Person` and `Licence_Person`: `LastSignInInteractive`, `LastSignInNonInteractive`, `LastSignInSuccessful`, each as landed and not combined, and `SignInDataCollected`, 0 when the feed has landed nothing: an empty date then says nothing, it is not "never signed in"). With device sign-in and long-lived tokens people work for weeks without the date moving; a restart and a password log-in do not count; work done through an application appears on the application, not on the person. A view whose name ends in `Person`, `Lookup` or `Export` may select a sign-in column plainly; every other use fails `tests\Test-SignInGuard.ps1`.

**What is measured against what.** Every age of use counts to the refresh date of the report (`ActivityAsOfUtc`), and every other age of the identity pack counts to `Identity_Setting.DataDate`, the day the newest complete load of `graph-users` ended; no view of the identity, mailboxes or sites packs uses the clock (`tests\Test-NoClock.ps1`). `Identity_ActivityStatus` carries the refresh date of each report, the day the reports were loaded and the lag in days between them, and the Use page of the dashboards shows them in its header.

**Guests.** The pack finds a guest that never accepted the invitation from the invitation state and its age (not a sign-in fact). Whether a guest signs in is not asked. Where a usage report lists the guest, the state of use is used (GUEST-NO-USE-RECORDED, GUEST-NO-RECENT-USE); a guest no report lists is Not known and is never a finding.
