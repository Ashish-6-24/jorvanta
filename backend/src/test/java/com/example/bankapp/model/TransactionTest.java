package com.example.bankapp.model;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;

import java.math.BigDecimal;
import java.time.LocalDateTime;
import org.junit.jupiter.api.Test;

class TransactionTest {

  @Test
  void constructorAndSettersExposeAllFields() {
    Account account = new Account("alice", "encoded");
    LocalDateTime timestamp = LocalDateTime.of(2026, 12, 18, 12, 0);

    Transaction transaction =
        new Transaction(new BigDecimal("25.00"), "Deposit", timestamp, account);

    assertEquals(new BigDecimal("25.00"), transaction.getAmount());
    assertEquals("Deposit", transaction.getType());
    assertEquals(timestamp, transaction.getTimestamp());
    assertEquals(account, transaction.getAccount());

    LocalDateTime updated = timestamp.plusHours(1);
    transaction.setId(9L);
    transaction.setAmount(new BigDecimal("30.00"));
    transaction.setType("Withdrawal");
    transaction.setTimestamp(updated);
    transaction.setAccount(null);

    assertEquals(9L, transaction.getId());
    assertEquals(new BigDecimal("30.00"), transaction.getAmount());
    assertEquals("Withdrawal", transaction.getType());
    assertEquals(updated, transaction.getTimestamp());
    assertNull(transaction.getAccount());
  }
}
