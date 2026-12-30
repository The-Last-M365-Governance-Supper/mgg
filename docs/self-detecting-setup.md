# A configuration that detects itself

**Status: design, not built. This is a map of where the project may go: it may or may not be built, and no date is promised.** It records a rule given by the author on 25 December 2026.

## The rule

At set-up the product reads the tenant and fills in what can be known. It does not arrive with assumptions about how an organisation is run.

| | What | Who decides |
|---|---|---|
| **Detected** | Facts the tenant states about itself | Nobody: they are read and shown |
| **Proposed** | What a fact means in this organisation | The organisation: the installer asks, a person confirms |

"The configuration must discover the nature of the tenant, and not presume to know it before the gathering of the evidence." [author's statement]

## Detected: read, never asked

- The domains of the tenant.
- The licences, and the plans inside each.
- Which attributes of accounts are filled in, for how many accounts, and with which values.
- Whether the directory is synchronised from on-premises or lives in the cloud only.
- Which rights the product's own application has been given, so that it switches on only the feeds it can run and says which are missing a permission.

## Proposed: found as a pattern, confirmed by a person

The installer never decides what an attribute or a naming habit means. It reports what it sees and asks.

> "Extension attribute 3 is filled in for 92% of people and has 11 different values. It looks like a type of user. Is it?"

The organisation answers yes, no, or what it really is. Only a confirmed answer becomes a rule, and it is stored as the organisation's own set-up with who decided it and when ([setup-tables.md](setup-tables.md)). An unanswered proposal changes nothing.

Patterns worth proposing:

- **A filled attribute with few distinct values**: likely a classification (a type of user, a unit, a location).
- **A mark on the name of accounts that are not staff**: a suffix, or a tag in the display name. Not every such account carries it.
- **A mark on service accounts**: a prefix or suffix. Customs differ from one organisation to the next, and inside one organisation over time.
- **Whether an account may sign in, together with the kind of its mailbox**: a service account may sign in; a shared mailbox or a room usually may not.

## A pattern is evidence only when it separates

A proposal is shown with two numbers: how many accounts the pattern catches, and how many of those look like ordinary people. A suffix such as `.ext` catches almost nobody by accident. A one-letter prefix followed by an underscore catches every person whose name begins with that letter.

- A pattern that catches many ordinary people is reported as "not a rule", with the count, and is not proposed.
- A rule is never made from a prefix alone. It needs a second fact: the kind of mailbox, the sign-in state, the absence of a manager.
- The organisation can still state a rule the installer did not find, or refuse one it did.

## What is never done

- No meaning is assigned by default. A rule table that nobody filled in stays empty, and what depends on it reads "not set up".
- No free text is interpreted. A notes field is "filled" or "empty" until the organisation says how to read it.
- Nothing is written to the tenant. Detection is reading.

## A sign worth reporting

Capacity that was bought and never allocated (storage, messages, compute) is a fact the tenant states about itself. It is reported as it is, with the suggestion that nobody may be watching that part.

## Where it attaches

The console's set-up already tests the sign-in and chooses feeds. The service-account rule of [licence-justification.md](licence-justification.md) and the entity mapping ([entity-dimension.md](entity-dimension.md)) are the first rule tables a confirmed proposal would fill.

## Open

- How many accounts a pattern must catch, and how clean it must be, before it is proposed at all.
- Whether proposals are made once at set-up or again when the tenant has changed.
- How a confirmed rule is shown later, so that a reader can see it was the organisation's decision and not the product's guess.
