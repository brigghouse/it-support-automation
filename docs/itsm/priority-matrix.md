# Priority matrix and SLA targets

Every ticket in this folder gets its priority from this table. The engineer
picks impact and urgency from the definitions below; the priority follows
from the matrix and is not chosen by feel or by who is shouting.

The setting is a fictional company, Contoso Logistics: about 300 staff, an
office in London (UK time) and one in Madrid (Spain time), Microsoft 365 with
Intune-managed Windows laptops, a small on-prem AD for the warehouse systems,
and a two-tier service desk (L1 service desk, L2 desktop and infrastructure).

## Impact: how much of the business is affected

| Impact | Definition | Examples |
| --- | --- | --- |
| High | A whole site or department, more than 25 users, a business-critical service, or a confirmed security compromise | Nobody in London can sign in; payroll run blocked; account takeover |
| Medium | A team or several users, or one critical role (for example the duty warehouse supervisor) | Finance team printer down at month end |
| Low | One user, or many users with a reasonable workaround | One laptop will not connect to VPN |

## Urgency: how quickly the impact grows

| Urgency | Definition |
| --- | --- |
| High | Work has stopped and there is no workaround, or there is a deadline today, or a security risk is spreading |
| Medium | Work is slowed; a workaround exists but is costly |
| Low | Inconvenience; can wait without real business cost |

## Matrix

| Impact \ Urgency | High | Medium | Low |
| --- | --- | --- | --- |
| **High** | P1 | P2 | P3 |
| **Medium** | P2 | P3 | P4 |
| **Low** | P3 | P4 | P4 |

Any P1 is declared a **major incident** by the duty lead and follows the
[major incident communication template](templates/major-incident-comms-template.md).
A suspected security incident is never below P2 until security has assessed it.

## SLA targets (incidents)

Business hours are 08:00 to 18:00 UK time, Monday to Friday (Madrid users are
covered 09:00 to 19:00 Spain time). P1 is covered 24x7 by the on-call engineer.

| Priority | First response | Customer updates | Resolution target |
| --- | --- | --- | --- |
| P1 | 15 minutes | Every 30 minutes | 4 hours |
| P2 | 30 minutes | Every 2 hours | 8 business hours |
| P3 | 4 business hours | Daily | 3 business days |
| P4 | 1 business day | On change | 10 business days |

"Response" means a person has acknowledged the ticket and contacted the
customer, not an automatic email. The clock pauses only while the ticket is
"Waiting for customer" and the customer has been told what we need.

## Service request targets (from the service catalogue)

| Request | Lead time | Fulfilment target |
| --- | --- | --- |
| New starter (account, licence, laptop) | 5 business days' notice from HR | Ready by 09:00 on the start date |
| Leaver | Same day as HR notice; immediate for dismissals | Access removed by the leaving time |
| Mover (department change) | 2 business days | By the effective date |
| Access to shared mailbox or folder | Manager approval required | 1 business day after approval |
| Software from the approved catalogue | None | 2 business days |
| Standard change (pre-approved model) | Per change model | As scheduled |

## Escalation

Functional and hierarchical escalation points are in the
[escalation matrix](templates/escalation-matrix.md). A ticket is escalated
hierarchically when 75 % of its resolution target has passed with no clear
fix in sight.
