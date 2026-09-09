# Eden AI privacy

- Eden AI is an online feature and requires authentication when enabled.
- No provider API key or service-role key belongs in the Flutter application.
- A future secure gateway must document provider retention separately; Incognito cannot claim that an external provider does not retain requests.
- Normal conversations may be persisted locally and synchronized only after explicit product configuration.
- Incognito conversations must not enter local history or sync queues.
- Bible reading and local research remain available without AI or network access.
- The current build has no AI network client and therefore sends no prompts.
