# CeraFlaw documentation

Start here. Every document lives in this folder and is versioned with the code, so
a change to behaviour should update the matching document in the same pull request.

| Area | Document | Read it when |
|---|---|---|
| Product & BA | [Business analysis & flows](product/business-analysis.md) | You want zero-to-one discovery, AS-IS/TO-BE, and user flow diagrams |
| | [Vision](product/vision.md) | You want to know what CeraFlaw is for and what it deliberately does not do |
| | [Personas](product/personas.md) | You need to know who uses it |
| | [User stories](product/user-stories.md) | You are planning, building or testing a feature |
| | [Requirements](product/requirements.md) | You need the functional and non-functional requirements |
| | [Roadmap](product/roadmap.md) | You want to know what comes after 1.0 |
| | [2.0 recommendations](product/v2-recommendations.md) | You want the plan for the mobile-first 2.0 product |
| | [2.0 backlog](product/backlog-v2.md) | You are planning or building 2.0 features |
| | [MVP+ scope](product/mvp-plus-scope.md) | You are planning the next release: Must/Should/Could, verdict rules, edge cases |
| | [Go-to-market](product/go-to-market.md) | You need ICP, pricing tiers, and the 3-minute demo script |
| UI/UX Design | [Design system](design/design-system.md) | You need color tokens, breakpoints, and component specs |
| | [Wireframes & IA](design/wireframes.md) | You want the navigation map and phone/desktop screen mockups |
| | [UI previews](design/previews/README.md) | You want saved screenshots of the current phone and desktop screens |
| Architecture | [Overview](architecture/overview.md) | You are new to the code |
| | [Tech stack](architecture/tech-stack.md) | You want to know what each technology does and why it was picked |
| | [Security architecture](architecture/security-architecture.md) | You need trust boundaries, STRIDE threat model, and compliance |
| | [Decision records](architecture/adr/README.md) | You want the reasoning behind a design choice |
| Delivery | [Zero-to-one plan](delivery/zero-to-one-plan.md) | You want the sprint breakdown and Definition of Done |
| Reference | [API](api/README.md) and [OpenAPI spec](api/openapi.yaml) | You are calling or changing the backend API |
| | [Database](data/database.md) | You are reading or changing stored data (includes ERD) |
| | [Model card](ml/model-card.md) | You are working with the detection model |
| | [Dataset card](ml/dataset-card.md) | You need the classes, weights and dataset tooling |
| | [Dataset plan](ml/dataset-plan.md) | You are collecting, labelling or splitting training data, or judging a new model |
| | [Open datasets](ml/open-datasets.md) | You want more defect types from public datasets (Roboflow, Kaggle, Mendeley) or RF-DETR |
| | [On-device export](ml/on-device-export.md) | You are exporting a model to Core ML or LiteRT for phones |
| Quality | [Test strategy](testing/strategy.md) | You are writing or running tests |
| Operations | [Configuration](operations/configuration.md) | You are setting up a machine |
| | [Deployment](operations/deployment.md) | You are installing CeraFlaw for real use |
| | [Troubleshooting](operations/troubleshooting.md) | Something is not working |
| | [Release process](operations/release-process.md) | You are cutting a release |
| | [Glossary](glossary.md) | A term is unclear |

The end-user manual shown inside the app is
[`frontend/assets/manual.md`](../frontend/assets/manual.md).
