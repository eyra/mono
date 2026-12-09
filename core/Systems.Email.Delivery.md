# `Systems.Email.Delivery`
[🔗](https://github.com/eyra/mono/blob/main/mica/systems/email/workers/delivery.ex#L1)

Sends one queued notification email.

A failed delivery fails the job, so Oban retries it. Five attempts, waiting
1, 4, 10 and 15 minutes in between, put the last try about 30 minutes after
the first: long enough to ride out an outage at the mail provider, short
enough that the mail doesn't arrive days late. After the last try the job
is discarded.

The reason a delivery failed is logged and kept on the job without the
recipient or the content of the email.

---

*Consult [api-reference.md](api-reference.md) for complete listing*
