import { describe, it, expect, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const wallet1 = accounts.get("wallet_1")!;
const wallet2 = accounts.get("wallet_2")!;

describe("OXC Governance", () => {
  beforeEach(() => {
    // Transfer and stake tokens for voting power
    simnet.callPublicFn(
      "oxc-token",
      "transfer",
      [Cl.uint(200000000000), Cl.principal(deployer), Cl.principal(wallet1), Cl.none()], // 200 OXC
      deployer
    );
    simnet.callPublicFn("oxc-staking", "stake", [Cl.uint(100000000000)], wallet1); // Stake 100 OXC
  });

  describe("Initial State", () => {
    it("should have zero proposals", () => {
      const result = simnet.callReadOnlyFn("oxc-governance", "get-proposal-count", [], deployer);
      expect(result.result).toBe(Cl.uint(0));
    });
  });

  describe("Voting Power", () => {
    it("should return staked amount as voting power", () => {
      const result = simnet.callReadOnlyFn("oxc-governance", "get-voting-power", [Cl.principal(wallet1)], deployer);
      expect(result.result).toBe(Cl.uint(100000000000));
    });

    it("should return zero for non-staker", () => {
      const result = simnet.callReadOnlyFn("oxc-governance", "get-voting-power", [Cl.principal(wallet2)], deployer);
      expect(result.result).toBe(Cl.uint(0));
    });
  });

  describe("Proposal Creation", () => {
    it("should create proposal with sufficient stake", () => {
      const result = simnet.callPublicFn(
        "oxc-governance",
        "create-proposal",
        [
          Cl.stringUtf8("Increase trading fees"),
          Cl.stringUtf8("Proposal to increase trading fees from 1% to 2%"),
          Cl.uint(1), // PROPOSAL-TYPE-PARAMETER
        ],
        wallet1
      );
      expect(result.result).toBeOk(Cl.uint(1)); // First proposal ID

      // Check proposal count
      const count = simnet.callReadOnlyFn("oxc-governance", "get-proposal-count", [], deployer);
      expect(count.result).toBe(Cl.uint(1));
    });

    it("should reject proposal without voting power", () => {
      const result = simnet.callPublicFn(
        "oxc-governance",
        "create-proposal",
        [
          Cl.stringUtf8("Bad proposal"),
          Cl.stringUtf8("This should fail"),
          Cl.uint(1),
        ],
        wallet2
      );
      expect(result.result).toBeErr(Cl.uint(3006)); // ERR-NO-VOTING-POWER
    });

    it("should reject invalid proposal type", () => {
      const result = simnet.callPublicFn(
        "oxc-governance",
        "create-proposal",
        [
          Cl.stringUtf8("Invalid type"),
          Cl.stringUtf8("This has invalid type"),
          Cl.uint(99), // Invalid type
        ],
        wallet1
      );
      expect(result.result).toBeErr(Cl.uint(3007)); // ERR-INVALID-PROPOSAL
    });
  });

  describe("Voting", () => {
    beforeEach(() => {
      // Create a proposal first
      simnet.callPublicFn(
        "oxc-governance",
        "create-proposal",
        [
          Cl.stringUtf8("Test Proposal"),
          Cl.stringUtf8("A test proposal for voting"),
          Cl.uint(1),
        ],
        wallet1
      );
    });

    it("should cast vote for proposal", () => {
      const result = simnet.callPublicFn(
        "oxc-governance",
        "vote",
        [Cl.uint(1), Cl.bool(true)], // Vote yes on proposal 1
        wallet1
      );
      expect(result.result).toBeOk(Cl.bool(true));
    });

    it("should reject double voting", () => {
      // Vote once
      simnet.callPublicFn("oxc-governance", "vote", [Cl.uint(1), Cl.bool(true)], wallet1);

      // Try to vote again
      const result = simnet.callPublicFn("oxc-governance", "vote", [Cl.uint(1), Cl.bool(false)], wallet1);
      expect(result.result).toBeErr(Cl.uint(3003)); // ERR-ALREADY-VOTED
    });

    it("should reject vote without voting power", () => {
      const result = simnet.callPublicFn("oxc-governance", "vote", [Cl.uint(1), Cl.bool(true)], wallet2);
      expect(result.result).toBeErr(Cl.uint(3006)); // ERR-NO-VOTING-POWER
    });

    it("should reject vote on non-existent proposal", () => {
      const result = simnet.callPublicFn("oxc-governance", "vote", [Cl.uint(999), Cl.bool(true)], wallet1);
      expect(result.result).toBeErr(Cl.uint(3002)); // ERR-PROPOSAL-NOT-FOUND
    });
  });

  describe("Proposal Cancellation", () => {
    beforeEach(() => {
      simnet.callPublicFn(
        "oxc-governance",
        "create-proposal",
        [Cl.stringUtf8("Test"), Cl.stringUtf8("Test desc"), Cl.uint(1)],
        wallet1
      );
    });

    it("should allow proposer to cancel", () => {
      const result = simnet.callPublicFn("oxc-governance", "cancel-proposal", [Cl.uint(1)], wallet1);
      expect(result.result).toBeOk(Cl.bool(true));
    });

    it("should reject cancellation by non-proposer", () => {
      const result = simnet.callPublicFn("oxc-governance", "cancel-proposal", [Cl.uint(1)], deployer);
      expect(result.result).toBeErr(Cl.uint(3001)); // ERR-NOT-AUTHORIZED
    });
  });
});
