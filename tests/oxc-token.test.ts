import { describe, it, expect, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const wallet1 = accounts.get("wallet_1")!;
const wallet2 = accounts.get("wallet_2")!;

describe("OXC Token", () => {
  describe("Token Metadata", () => {
    it("should return correct name", () => {
      const result = simnet.callReadOnlyFn("oxc-token", "get-name", [], deployer);
      expect(result.result).toBeOk(Cl.stringAscii("0xCast Token"));
    });

    it("should return correct symbol", () => {
      const result = simnet.callReadOnlyFn("oxc-token", "get-symbol", [], deployer);
      expect(result.result).toBeOk(Cl.stringAscii("OXC"));
    });

    it("should return correct decimals", () => {
      const result = simnet.callReadOnlyFn("oxc-token", "get-decimals", [], deployer);
      expect(result.result).toBeOk(Cl.uint(6));
    });

    it("should return correct total supply", () => {
      const result = simnet.callReadOnlyFn("oxc-token", "get-total-supply", [], deployer);
      expect(result.result).toBeOk(Cl.uint(100000000000000)); // 100M with 6 decimals
    });
  });

  describe("Initial Distribution", () => {
    it("should assign total supply to deployer", () => {
      const result = simnet.callReadOnlyFn("oxc-token", "get-balance", [Cl.principal(deployer)], deployer);
      expect(result.result).toBeOk(Cl.uint(100000000000000));
    });

    it("should have zero balance for other accounts", () => {
      const result = simnet.callReadOnlyFn("oxc-token", "get-balance", [Cl.principal(wallet1)], deployer);
      expect(result.result).toBeOk(Cl.uint(0));
    });
  });

  describe("Transfers", () => {
    it("should transfer tokens successfully", () => {
      const amount = 1000000; // 1 OXC
      const result = simnet.callPublicFn(
        "oxc-token",
        "transfer",
        [Cl.uint(amount), Cl.principal(deployer), Cl.principal(wallet1), Cl.none()],
        deployer
      );
      expect(result.result).toBeOk(Cl.bool(true));

      // Check balances
      const balance1 = simnet.callReadOnlyFn("oxc-token", "get-balance", [Cl.principal(wallet1)], deployer);
      expect(balance1.result).toBeOk(Cl.uint(amount));
    });

    it("should fail when sender is not tx-sender", () => {
      const result = simnet.callPublicFn(
        "oxc-token",
        "transfer",
        [Cl.uint(1000000), Cl.principal(wallet1), Cl.principal(wallet2), Cl.none()],
        deployer
      );
      expect(result.result).toBeErr(Cl.uint(1002)); // ERR-NOT-TOKEN-OWNER
    });

    it("should fail with insufficient balance", () => {
      const result = simnet.callPublicFn(
        "oxc-token",
        "transfer",
        [Cl.uint(1000000), Cl.principal(wallet1), Cl.principal(wallet2), Cl.none()],
        wallet1
      );
      expect(result.result).toBeErr(Cl.uint(1003)); // ERR-INSUFFICIENT-BALANCE
    });

    it("should fail with zero amount", () => {
      const result = simnet.callPublicFn(
        "oxc-token",
        "transfer",
        [Cl.uint(0), Cl.principal(deployer), Cl.principal(wallet1), Cl.none()],
        deployer
      );
      expect(result.result).toBeErr(Cl.uint(1004)); // ERR-INVALID-AMOUNT
    });
  });

  describe("Allowances", () => {
    it("should approve spender", () => {
      const result = simnet.callPublicFn(
        "oxc-token",
        "approve",
        [Cl.principal(wallet1), Cl.uint(1000000)],
        deployer
      );
      expect(result.result).toBeOk(Cl.bool(true));

      const allowance = simnet.callReadOnlyFn(
        "oxc-token",
        "get-allowance",
        [Cl.principal(deployer), Cl.principal(wallet1)],
        deployer
      );
      expect(allowance.result).toBeOk(Cl.uint(1000000));
    });

    it("should transfer using allowance", () => {
      // First approve
      simnet.callPublicFn("oxc-token", "approve", [Cl.principal(wallet1), Cl.uint(1000000)], deployer);

      // Then transfer-from
      const result = simnet.callPublicFn(
        "oxc-token",
        "transfer-from",
        [Cl.uint(500000), Cl.principal(deployer), Cl.principal(wallet2), Cl.none()],
        wallet1
      );
      expect(result.result).toBeOk(Cl.bool(true));

      // Check remaining allowance
      const allowance = simnet.callReadOnlyFn(
        "oxc-token",
        "get-allowance",
        [Cl.principal(deployer), Cl.principal(wallet1)],
        deployer
      );
      expect(allowance.result).toBeOk(Cl.uint(500000));
    });
  });

  describe("Admin Functions", () => {
    it("should allow owner to set token URI", () => {
      const result = simnet.callPublicFn(
        "oxc-token",
        "set-token-uri",
        [Cl.some(Cl.stringUtf8("https://new-uri.com"))],
        deployer
      );
      expect(result.result).toBeOk(Cl.bool(true));
    });

    it("should reject non-owner setting token URI", () => {
      const result = simnet.callPublicFn(
        "oxc-token",
        "set-token-uri",
        [Cl.some(Cl.stringUtf8("https://hacker.com"))],
        wallet1
      );
      expect(result.result).toBeErr(Cl.uint(1001)); // ERR-NOT-AUTHORIZED
    });
  });
});
