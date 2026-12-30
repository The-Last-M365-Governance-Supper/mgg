# The model: object and container

**Status: design, not built. This is a map of where the project may go: it may or may not be built, and no date is promised.** It records a decision of the author of 25 December 2026. Today each pack describes its own objects in its own views; the engine joins them only through the ownership, entity and action views.

## Two declarations

- **Object.** Anything the tenant holds that can be named and read: a user, a mailbox, a site, an application, a team, a room, a device, a workspace, a licence.
- **Container.** An object that holds other objects, and to which things are given. A directory group is the common one. A SharePoint site group, an Exchange role group and the role of a workspace are containers too: they are not in the directory, and they behave the same way.

"Everything else is an object." [author's statement] A container is itself an object, so whatever an object has, a container has.

## What every object has

An identity, a kind, an owner, an entity, a creation date, a state, and the date it was last read. A container adds: how it fills (assigned by hand, or by a rule), what it contains directly and through containers inside it, and its size.

## Two relations

- **contains**: a container holds an object.
- **is given**: an object or a container is given something on another object, with a right. Access to a site, a licence, a role, an assignment to an application are all this relation with a different target.

## What it explains

| Case | Reading |
|---|---|
| A team | An object that hangs on a container (its group), with the group's site and mailbox |
| A licence that arrives through a group | A container is given a product; the seat of a person follows from "contains" |
| A dynamic group | A container whose "contains" is a rule, not a list |
| A person named directly on a site | An object given a right with no container between |
| "Who can reach this?", "who gets this licence?", "who can use this application?" | One question: follow "is given" to the containers, then "contains" to the objects |

## What follows for the engine

- One way to ask about a container, used by every pack ([completeness.md](completeness.md), rule 7): resolve it, read it directly when it is missing, say when it is new, deleted or could not be read, and give its kind and size once.
- A very large container is never a complete set at one moment; what it is given can still be reported from complete lists.
- The states of an object (new, not yet read, not yet matched, gone) are the same for every kind, so a report does not invent its own words for them.

## Open

- Whether the engine offers the two relations as views every pack feeds, as it does for ownership, or leaves them to each pack.
- Containers inside containers: how deep to follow, and how to show a figure that depends on a container too large to read whole.
