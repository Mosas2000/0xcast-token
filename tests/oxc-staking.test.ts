import { describe, it, expect, beforeEach } from "vitest";
import { Cl } from "@stacks/transactions";

const accounts = simnet.getAccounts();
const deployer = accounts.get("deployer")!;
const wallet1 = accounts.get("wallet_1")!;
const wallet2 = accounts.get("wallet_2")!;

describe("OXC Staking", () => {
  beforeEach(() => {
    // Transfer tokens to wallet1 for staking tests
    simnet.callPublicFn(
      "oxc-token",
      "transfer",
      [Cl.uint(10000000000), Cl.principal(deployer), Cl.principal(wallet1), Cl.none()],
      deployer
    );
  });

  describe("Initial State", () => {
    it("should have zero total staked", () => {
      const result = simnet.callReadOnlyFn("oxc-staking", "get-total-staked", [], deployer);
      expect(result.result).toBe(Cl.uint(0));
    });

    it("should have no stake for new user", () => {
      const result = simnet.callReadOnlyFn("oxc-staking", "get-stake", [Cl.principal(wallet2)], deployer);
      expect(result.result).toBe(Cl.none());
    });
  });

  describe("Staking", () => {
    it("should stake tokens successfully", () => {
      const stakeAmount = 5000000; // 5 OXC
      const result = simnet.callPublicFn("oxc-staking", "stake", [Cl.uint(stakeAmount)], wallet1);
      expect(result.result).toBeOk(Cl.bool(true));

      // Check stake info
      const stakeInfo = simnet.callReadOnlyFn("oxc-staking", "get-stake", [Cl.principal(wallet1)], deployer);
      expect(stakeInfo.result).not.toBe(Cl.none());
    });

    it("should reject stake below minimum", () => {
      const result = simnet.callPublicFn("oxc-staking", "stake", [Cl.uint(100)], wallet1);
      expect(result.result).toBeErr(Cl.uint(2005)); // ERR-INVALID-AMOUNT
    });

    it("should update total staked", () => {
      const stakeAmount = 5000000;
      simnet.callPublicFn("oxc-staking", "stake", [Cl.uint(stakeAmount)], wallet1);

      const totalStaked = simnet.callReadOnlyFn("oxc-staking", "get-total-staked", [], deployer);
      expect(totalStaked.result).toBe(Cl.uint(stakeAmount));
    });
  });

  describe("Unstaking", () => {
    it("should fail unstaking before lock period", () => {
      // First stake
      simnet.callPublicFn("oxc-staking", "stake", [Cl.uint(5000000)], wallet1);

      // Try to unstake immediately
      const result = simnet.callPublicFn("oxc-staking", "unstake", [Cl.uint(5000000)], wallet1);
      expect(result.result).toBeErr(Cl.uint(2004)); // ERR-STAKE-LOCKED
    });

    it("should fail unstaking with no stake", () => {
      const result = simnet.callPublicFn("oxc-staking", "unstake", [Cl.uint(1000000)], wallet2);
      expect(result.result).toBeErr(Cl.uint(2003)); // ERR-NO-STAKE
    });
  });

  describe("Rewards", () => {
    it("should calculate pending rewards", () => {
      // Stake tokens
      simnet.callPublicFn("oxc-staking", "stake", [Cl.uint(5000000)], wallet1);

      // Check pending rewards (will be 0 or small initially)
      const rewards = simnet.callReadOnlyFn("oxc-staking", "get-pending-rewards", [Cl.principal(wallet1)], deployer);
      expect(rewards.result).toBeOk(Cl.uint(0)); // No rewards immediately
    });
  });

  describe("Add Rewards", () => {
    it("should add to reward pool", () => {
      const rewardAmount = 1000000000; // 1000 OXC
      const result = simnet.callPublicFn("oxc-staking", "add-rewards", [Cl.uint(rewardAmount)], deployer);
      expect(result.result).toBeOk(Cl.bool(true));

      const pool = simnet.callReadOnlyFn("oxc-staking", "get-reward-pool", [], deployer);
      expect(pool.result).toBe(Cl.uint(rewardAmount));
    });
  });
});
