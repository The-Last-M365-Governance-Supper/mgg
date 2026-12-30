# Checks of the generated pages of the identity pack. Data only: each entry names figures of the pages that must agree.
@{
    Equal = @(
        @{
            A = @{
                File = 'identity-methods'
                Id = 'IME.0t'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'methods'
            }
            Name = 'Registered methods, all kinds: Methods against the status topic methods'
        }
        @{
            A = @{
                Sum = @(
                    @{
                        File = 'identity-changes'
                        Id = 'ICH.1'
                    }
                    @{
                        File = 'identity-changes'
                        Id = 'ICH.2'
                    }
                    @{
                        File = 'identity-changes'
                        Id = 'ICH.5'
                    }
                    @{
                        File = 'identity-changes'
                        Id = 'ICH.6'
                    }
                )
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'changes'
            }
            Name = 'Account changes: Changes (moved up + moved down + added + removed) against the status topic changes'
        }
        @{
            A = @{
                File = 'identity-overview'
                Id = 'IOV.1'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'overview'
            }
            Name = 'Accounts: Overview against the status topic'
        }
        @{
            A = @{
                File = 'identity-overview'
                Id = 'IOV.8'
            }
            B = @{
                File = 'identity-action-list'
                Id = 'IAL.1'
            }
            Name = 'Open findings: Overview against the Action list'
        }
        @{
            A = @{
                File = 'identity-action-list'
                Id = 'IAL.1'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'actions'
            }
            Name = 'Open findings: Action list against the status topic'
        }
        @{
            A = @{
                File = 'identity-overview'
                Id = 'IOV.1'
            }
            B = @{
                File = 'identity-entities'
                Id = 'IEN.1'
            }
            Name = 'Accounts: Overview against Entities (one entity row per account)'
        }
        @{
            A = @{
                File = 'identity-sign-in-strength'
                Id = 'ISS.1'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'strength'
            }
            Name = 'Accounts read: Sign-in strength against the status topic'
        }
        @{
            A = @{
                File = 'identity-weak-methods'
                Id = 'IWM.1'
            }
            B = @{
                File = 'identity-sign-in-strength'
                Id = 'ISS.4'
            }
            Name = 'Phone is the strongest: Weak methods against Sign-in strength'
        }
        @{
            A = @{
                File = 'identity-weak-methods'
                Id = 'IWM.3'
            }
            B = @{
                File = 'identity-sign-in-strength'
                Id = 'ISS.5'
            }
            Name = 'No method that counts: Weak methods against Sign-in strength'
        }
        @{
            A = @{
                File = 'identity-no-protection'
                Id = 'INP.2'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'no-protection'
            }
            Name = 'Not explained: No protection against the status topic'
        }
        @{
            A = @{
                File = 'identity-no-protection'
                Id = 'INP.3'
            }
            B = @{
                File = 'identity-action-list'
                Id = 'IAL.7'
            }
            Name = 'Exemption ended: No protection against the Action list rule NOPROT-EXPIRED'
        }
        @{
            A = @{
                File = 'identity-privileged-accounts'
                Id = 'IPA.2'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'privileged'
            }
            Name = 'Below the strongest tier: Privileged accounts against the status topic'
        }
        @{
            A = @{
                File = 'identity-privileged-accounts'
                Id = 'IPA.2'
            }
            B = @{
                File = 'identity-action-list'
                Id = 'IAL.5'
            }
            Name = 'Below the strongest tier: Privileged accounts against the Action list rule PRIV-WEAK'
        }
        @{
            A = @{
                File = 'identity-roles'
                Id = 'IRO.8'
            }
            B = @{
                File = 'identity-privileged-accounts'
                Id = 'IPA.4'
            }
            Name = 'Role holders on disabled accounts: Roles against Privileged accounts'
        }
        @{
            A = @{
                File = 'identity-guests'
                Id = 'IGU.1'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'guests'
            }
            Name = 'Guests: Guests against the status topic'
        }
        @{
            A = @{
                File = 'identity-guests'
                Id = 'IGU.1'
            }
            B = @{
                File = 'identity-overview'
                Id = 'IOV.3'
            }
            Name = 'Guests: Guests against Overview'
        }
        @{
            A = @{
                File = 'identity-guests'
                Id = 'IGU.1'
            }
            B = @{
                File = 'identity-guest-domains'
                Id = 'IGD.4'
            }
            Name = 'Guests: Guests against Guest domains'
        }
        @{
            A = @{
                File = 'identity-guests'
                Id = 'IGU.5'
            }
            B = @{
                File = 'identity-action-list'
                Id = 'IAL.8'
            }
            Name = 'Guests from a domain that is not approved: Guests against the Action list rule GUEST-UNAPPROVED'
        }
        @{
            A = @{
                File = 'identity-guests'
                Id = 'IGU.2'
            }
            B = @{
                File = 'identity-action-list'
                Id = 'IAL.9'
            }
            Name = 'Invitations not accepted: Guests against the Action list rule GUEST-PENDING (equal while the setting PendingInviteDays is its default)'
        }
        @{
            A = @{
                File = 'identity-guests'
                Id = 'IGU.4'
            }
            B = @{
                File = 'identity-action-list'
                Id = 'IAL.12'
            }
            Name = 'Disabled guests: Guests against the Action list rule GUEST-DISABLED'
        }
        @{
            A = @{
                File = 'identity-use-by-workload'
                Id = 'IUW.14'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'use'
            }
            Name = 'Members who hold a paid licence and show no recent use: Use by workload against the status topic'
        }
        @{
            A = @{
                File = 'identity-use-by-workload'
                Id = 'IUW.14'
            }
            B = @{
                File = 'identity-action-list'
                Id = 'IAL.13'
            }
            Name = 'Members who hold a paid licence and show no recent use: Use by workload against the Action list rule NOUSE-LICENSED'
        }
        @{
            A = @{
                File = 'identity-use-by-workload'
                Id = 'IUW.7'
            }
            B = @{
                File = 'identity-about'
                Id = 'IAB.3'
            }
            Name = 'Usage reports as of: Use by workload against About'
        }
        @{
            A = @{
                File = 'identity-about'
                Id = 'IAB.1'
            }
            B = @{
                StatusView = 'Identity_Status'
                Topic = 'data-age'
            }
            Name = 'Sources not fresh: About against the status topic'
        }
        @{
            A = @{
                File = 'identity-privileged-accounts'
                Id = 'IPA.9'
            }
            B = @{
                File = 'identity-privileged-accounts'
                Id = 'IPA.3'
            }
            Name = 'Privileged accounts, methods not read: counter against the account list'
        }
    )
    Rules = @(
        @{
            Check = 'NoViewTwice'
            Says = 'No generated query names one view twice: SQLite expands a view once per mention and then fails where other versions run; the rule holds for every view.'
        }
        @{
            Check = 'NeedNotOnOwnView'
            Says = 'A Needs entry never looks at the view its own tile, table, strip or chart reads: the generated query would name that view twice. It looks at the setup table, the basis row or the status view instead.'
        }
    )
    Sums = @(
        @{
            File = 'identity-overview'
            Parent = 'IOV.8'
            Parts = @(
                'IOV.9'
                'IOV.9b'
                'IOV.9c'
            )
            Says = 'Open findings = priority 1 + priority 2 + priority 3'
        }
        @{
            File = 'identity-overview'
            Parent = 'IOV.1'
            Parts = @(
                'IOV.2'
                'IOV.3'
            )
            Says = 'Accounts = members + guests (the engine''s two user types)'
        }
        @{
            File = 'identity-overview'
            Parent = 'IOV.1'
            Parts = @(
                'IOV.4'
                'IOV.5'
                'IOV.6'
                'IOV.7'
            )
            Says = 'Accounts = enabled members + disabled members + enabled guests + disabled guests'
        }
        @{
            File = 'identity-overview'
            Parent = 'IOV.1'
            Parts = @()
            PartsOfChart = 'IOV.11'
            Says = 'Accounts = the bars of the chart by account type'
        }
        @{
            File = 'identity-overview'
            Parent = 'IOV.1'
            Parts = @()
            PartsOfChart = 'IOV.13'
            Says = 'Accounts = the bars of the chart by state of use (the engine''s five states)'
        }
        @{
            File = 'identity-action-list'
            Parent = 'IAL.1'
            Parts = @(
                'IAL.5'
                'IAL.6'
                'IAL.7'
                'IAL.8'
                'IAL.9'
                'IAL.10'
                'IAL.11'
                'IAL.12'
                'IAL.13'
            )
            Says = 'Open findings = the nine rules that are on by default (the two rules that are off say so in words and are left out)'
        }
        @{
            File = 'identity-sign-in-strength'
            Parent = 'ISS.1'
            Parts = @(
                'ISS.2'
                'ISS.3'
                'ISS.4'
                'ISS.5'
            )
            Says = 'Accounts read = phishing-resistant + strong app + phone + none (the engine''s four tiers)'
        }
        @{
            File = 'identity-sign-in-strength'
            Parent = 'ISS.1'
            Parts = @()
            PartsOfChart = 'ISS.7'
            Says = 'Accounts read = the bars of the chart by strongest method'
        }
        @{
            File = 'identity-no-protection'
            Parent = 'INP.1'
            Parts = @(
                'INP.2'
                'INP.4'
            )
            Says = 'On the worklist = not explained + explained'
        }
        @{
            File = 'identity-no-protection'
            Parent = 'INP.1'
            Parts = @()
            PartsOfChart = 'INP.9'
            Says = 'On the worklist = the bars of the chart by status'
        }
        @{
            File = 'identity-privileged-accounts'
            Parent = 'IPA.1'
            Parts = @()
            PartsOfChart = 'IPA.5'
            Says = 'Privileged accounts, enabled = the bars of the chart by strongest method'
        }
        @{
            File = 'identity-privileged-accounts'
            Parent = 'IPA.1'
            Parts = @()
            PartsOfChart = 'IPA.6'
            Says = 'Privileged accounts, enabled = the bars of the chart by number of privileged roles'
        }
        @{
            File = 'identity-roles'
            Parent = 'IRO.1'
            Parts = @(
                'IRO.4'
                'IRO.5'
            )
            Says = 'Role assignments = held through a group + held directly (the engine''s two ways)'
        }
        @{
            File = 'identity-roles'
            Parent = 'IRO.1'
            Parts = @()
            PartsOfChart = 'IRO.9'
            Says = 'Role assignments = the bars of the chart by role'
        }
        @{
            File = 'identity-roles'
            Parent = 'IRO.1'
            Parts = @()
            PartsOfChart = 'IRO.10'
            Says = 'Role assignments = the bars of the chart by scope'
        }
        @{
            File = 'identity-methods'
            Parent = 'IME.5'
            Parts = @()
            PartsOfChart = 'IME.10'
            Says = 'Kinds the table rates = the bars of the chart by tier'
        }
        @{
            File = 'identity-guests'
            Parent = 'IGU.1'
            Parts = @(
                'IGU.2'
                'IGU.3'
            )
            Says = 'Guests = invitation not accepted + accepted (the engine''s two states)'
        }
        @{
            File = 'identity-guests'
            Parent = 'IGU.1'
            Parts = @(
                'IGU.9'
                'IGU.10'
                'IGU.11'
                'IGU.12'
            )
            Says = 'Guests = use recorded + no recent use + no use recorded + not known (no guest is not applicable on the demo)'
        }
        @{
            File = 'identity-guests'
            Parent = 'IGU.1'
            Parts = @()
            PartsOfChart = 'IGU.13'
            Says = 'Guests = the bars of the chart by state of use'
        }
        @{
            File = 'identity-guest-domains'
            Parent = 'IGD.4'
            Parts = @()
            PartsOfChart = 'IGD.5'
            Says = 'Guests from those domains = the bars of the chart by source domain'
        }
        @{
            File = 'identity-use-by-workload'
            Parent = 'IUW.1'
            Parts = @(
                'IUW.2'
                'IUW.3'
                'IUW.4'
                'IUW.5'
                'IUW.6'
            )
            Says = 'Accounts = used + no recent use + no use recorded + not known + not applicable (the engine''s five states)'
        }
        @{
            File = 'identity-use-by-workload'
            Parent = 'IUW.13'
            Parts = @(
                'IUW.14'
                'IUW.15'
            )
            Says = 'Enabled members with no recent use = holding a paid licence + holding none'
        }
        @{
            File = 'identity-entities'
            Parent = 'IEN.1'
            Parts = @(
                'IEN.2'
                'IEN.3'
                'IEN.4'
                'IEN.5'
            )
            Says = 'Accounts = set explicitly + from the account + not in the map + unknown (the four confidences of the engine)'
        }
        @{
            File = 'identity-entities'
            Parent = 'IEN.1'
            Parts = @()
            PartsOfChart = 'IEN.7'
            Says = 'Accounts = the bars of the chart by how the entity is known'
        }
        @{
            File = 'identity-entities'
            Parent = 'IEN.1'
            Parts = @()
            PartsOfChart = 'IEN.8'
            Says = 'Accounts = the bars of the chart by entity group'
        }
        @{
            File = 'identity-indicators'
            Parent = 'IIN.1'
            Parts = @(
                'IIN.2'
                'IIN.3'
                'IIN.4'
            )
            Says = 'Rules = on + only observed + off (the engine''s three modes)'
        }
    )
}
