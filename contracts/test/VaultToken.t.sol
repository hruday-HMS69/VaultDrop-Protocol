// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {VaultToken} from "../src/VaultToken.sol";

contract VaultTokenTest is Test {
    VaultToken public token;
    address public admin = address(0xA11CE);
    address public minter = address(0xB0B);
    address public user = address(0xCAFE);

    uint256 public constant CAP = 1_000_000 ether;

    function setUp() public {
        vm.prank(admin);
        token = new VaultToken(CAP, admin);
            bytes32 minterRole = token.MINTER_ROLE();

        vm.prank(admin);
        token.grantRole(minterRole, minter);
    }

    function test_MintByMinter_Succeeds() public {
        uint256 amount = 100 ether;

        vm.prank(minter);
        token.mint(user, amount);

        assertEq(token.balanceOf(user), amount);
        assertEq(token.totalSupply(), amount);
    }

    function test_MintByNonMinter_Reverts() public {
        vm.prank(user);
        vm.expectRevert();
        token.mint(user, 100 ether);
    }

    function test_MintBeyondCap_Reverts() public {
        vm.prank(minter);
        vm.expectRevert("VaultToken: cap exceeded");
        token.mint(user, CAP + 1 ether);
    }
}