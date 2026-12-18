# Security policy

## Supported versions

| Version | Supported |
|---|---|
| 1.x (latest release) | Yes |
| Older | No |

## Reporting a vulnerability

Please do **not** open a public issue for security problems.

Report privately through GitHub: on the repository page open **Security**, then
**Report a vulnerability**. Include what you found, how to reproduce it, and what an
attacker could do with it. You should get a reply within 7 days, and a fix or plan
within 30 days for confirmed issues.

## Security model

CeraFlaw is designed for a single inspection station on a trusted local network.

- The backend API has **no authentication** and allows cross-origin requests. Anyone who
  can reach the port can start or stop inspections and delete history.
- By default it listens only on `127.0.0.1`. The Docker image listens on `0.0.0.0`
  inside the container; publish it as `-p 127.0.0.1:5000:5000` unless the app runs on
  another machine.
- If the backend must be reachable from another machine, restrict the port with a
  firewall to that machine only, or put it behind a reverse proxy with authentication.
- Model files (`*.pt`) are Python pickles and can run code when loaded. Only use weights
  from a trusted source.
- The camera feed may show people. Follow your site's rules on recording and do not
  expose the stream outside the plant network.

API key support is planned (user story CF-1008).
