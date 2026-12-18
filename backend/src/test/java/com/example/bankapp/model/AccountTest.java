package com.example.bankapp.model;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.security.core.authority.SimpleGrantedAuthority;

class AccountTest {

  @Test
  void constructorSetsDefaultUserDetailsFields() {
    Account account = new Account("alice", "encoded");

    assertEquals("alice", account.getUsername());
    assertEquals("encoded", account.getPassword());
    assertEquals("alice", account.getFullName());
    assertEquals("Checking", account.getAccountTier());
    assertEquals(BigDecimal.ZERO, account.getBalance());
    assertNotNull(account.getCreatedAt());
    assertTrue(account.isAccountNonExpired());
    assertTrue(account.isAccountNonLocked());
    assertTrue(account.isCredentialsNonExpired());
    assertTrue(account.isEnabled());
    assertEquals(
        List.of(new SimpleGrantedAuthority("ROLE_USER")), List.copyOf(account.getAuthorities()));
  }

  @Test
  void applyDefaultsFillsBlankFields() {
    Account account = new Account();
    account.setUsername("alice");
    account.setFullName("  ");
    account.setAccountTier("");
    account.setBalance(null);
    account.setCreatedAt(null);

    account.applyDefaults();

    assertEquals("alice", account.getFullName());
    assertEquals("Checking", account.getAccountTier());
    assertEquals(BigDecimal.ZERO, account.getBalance());
    assertNotNull(account.getCreatedAt());
  }

  @Test
  void applyDefaultsFallsBackToCustomerAndPreservesExistingValues() {
    Account account = new Account();
    account.setAccountTier(null);
    LocalDateTime created = LocalDateTime.of(2026, 12, 18, 10, 0);
    account.setCreatedAt(created);

    account.applyDefaults();

    assertEquals("Customer", account.getFullName());
    assertEquals("Checking", account.getAccountTier());
    assertEquals(BigDecimal.ZERO, account.getBalance());
    assertEquals(created, account.getCreatedAt());
  }

  @Test
  void gettersAndSettersRoundTrip() {
    Account account = new Account();
    LocalDateTime created = LocalDateTime.of(2026, 12, 18, 11, 0);
    List<Transaction> transactions = List.of(new Transaction());

    account.setId(7L);
    account.setUsername("bob");
    account.setPassword("secret");
    account.setFullName("Bob Smith");
    account.setAccountTier("Savings");
    account.setBalance(new BigDecimal("42.50"));
    account.setCreatedAt(created);
    account.setTransactions(transactions);

    assertEquals(7L, account.getId());
    assertEquals("bob", account.getUsername());
    assertEquals("secret", account.getPassword());
    assertEquals("Bob Smith", account.getFullName());
    assertEquals("Savings", account.getAccountTier());
    assertEquals(new BigDecimal("42.50"), account.getBalance());
    assertEquals(created, account.getCreatedAt());
    assertEquals(transactions, account.getTransactions());
  }
}
