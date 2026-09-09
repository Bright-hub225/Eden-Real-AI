# Eden AI research flow

The intended grounded flow is:

1. Classify the user request.
2. Retrieve bounded Scripture and available local research records.
3. Label each context item by provenance.
4. Send only relevant context to a secure server-side AI gateway.
5. Render AI explanation separately from Scripture/database facts.
6. Resolve verified citations back to the Bible reader.
7. Save only when the user explicitly chooses a local study destination.

This flow is documented now but not presented as working until authentication, retrieval, gateway, and persistence are implemented.
