# Security Policy

## Scope & Educational Notice

**Solvent** is a smart contract security audit and hardening portfolio project targeting the **EcoLend** DeFi lending protocol.

- `src/vulnerable/EcoLend_vulnerable.sol` is **intentionally vulnerable** and exists solely for security research, proof-of-concept demonstration, and educational evaluation. **Never deploy it to mainnet or any environment holding real funds.**
- `src/attacks/EcoLend_Attaquant.sol` contains proof-of-concept exploit contracts intended exclusively for authorized local Foundry testing against `EcoLend_vulnerable.sol` and resistance testing against `EcoLend_Securise.sol`.
- `src/secured/EcoLend_Securise.sol` is the hardened reference implementation verified against the documented scope (F-01 through F-08) and has not undergone an independent third-party commercial audit.

## Reporting a Vulnerability

If you discover a security issue in `src/secured/EcoLend_Securise.sol`, the test suite, or the CI/build tooling:

1. **Do not** open a public issue with live exploit details.
2. Use GitHub's **Private Vulnerability Reporting** feature on this repository (`Security` tab -> `Report a vulnerability`), or contact the maintainers directly via GitHub (`@Rami-Boubakri` or `@RayenHaouas`).
3. Include a clear description of the issue, affected file/function, and a minimal Foundry reproduction test if possible.

We will acknowledge reports promptly and credit reporters in `CHANGELOG.md` once resolved.