package com.example.bankapp.controller;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertSame;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.example.bankapp.model.Account;
import com.example.bankapp.model.Transaction;
import com.example.bankapp.service.AccountService;
import java.math.BigDecimal;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Page;
import org.springframework.ui.ExtendedModelMap;
import org.springframework.ui.Model;
import org.springframework.web.servlet.mvc.support.RedirectAttributesModelMap;

class BankControllerTest {

  private AccountService accountService;
  private BankController controller;
  private Account account;

  @BeforeEach
  void setUp() {
    accountService = mock(AccountService.class);
    controller = new BankController(accountService);
    account = new Account("alice", "encoded");
    account.setId(1L);
  }

  @Test
  void simpleRoutesReturnExpectedViews() {
    assertEquals("redirect:/dashboard", controller.home());
    assertEquals("login", controller.loginPage());
    assertEquals("register", controller.registerPage());
  }

  @Test
  void registerReRendersFormWithValidationError() {
    when(accountService.registerAccount("", "")).thenReturn("Username is required.");
    Model model = new ExtendedModelMap();

    String view = controller.register("", "", model);

    assertEquals("register", view);
    assertEquals("Username is required.", model.getAttribute("error"));
    assertEquals("", model.getAttribute("enteredUsername"));
  }

  @Test
  void registerHandlesNullUsernameWithoutNullPointerException() {
    when(accountService.registerAccount("", "")).thenReturn("Username is required.");
    Model model = new ExtendedModelMap();

    String view = controller.register(null, "", model);

    assertEquals("register", view);
    assertEquals("Username is required.", model.getAttribute("error"));
    assertEquals("", model.getAttribute("enteredUsername"));
  }

  @Test
  void registerRedirectsToLoginOnSuccess() {
    when(accountService.registerAccount("alice", "password")).thenReturn(null);

    String view = controller.register("alice", "password", new ExtendedModelMap());

    assertEquals("redirect:/login?registered", view);
  }

  @Test
  void dashboardAddsFreshAccountAndRecentTransactions() {
    List<Transaction> recent = List.of(new Transaction());
    when(accountService.getFreshAccount(account)).thenReturn(account);
    when(accountService.getRecentTransactions(account)).thenReturn(recent);
    Model model = new ExtendedModelMap();

    String view = controller.dashboard(account, model);

    assertEquals("dashboard", view);
    assertSame(account, model.getAttribute("account"));
    assertEquals(recent, model.getAttribute("recentTransactions"));
  }

  @Test
  void depositAddsFlashErrorOnlyWhenServiceFails() {
    BigDecimal amount = new BigDecimal("10.00");
    when(accountService.deposit(account, amount)).thenReturn("Please enter a valid amount.");
    RedirectAttributesModelMap failed = new RedirectAttributesModelMap();

    assertEquals("redirect:/dashboard", controller.deposit(account, amount, failed));
    assertEquals("Please enter a valid amount.", failed.getFlashAttributes().get("error"));

    when(accountService.deposit(account, amount)).thenReturn(null);
    RedirectAttributesModelMap succeeded = new RedirectAttributesModelMap();
    assertEquals("redirect:/dashboard", controller.deposit(account, amount, succeeded));
    assertTrue(succeeded.getFlashAttributes().isEmpty());
  }

  @Test
  void withdrawAddsFlashErrorOnlyWhenServiceFails() {
    BigDecimal amount = new BigDecimal("10.00");
    when(accountService.withdraw(account, amount)).thenReturn("Insufficient funds.");
    RedirectAttributesModelMap failed = new RedirectAttributesModelMap();

    assertEquals("redirect:/dashboard", controller.withdraw(account, amount, failed));
    assertEquals("Insufficient funds.", failed.getFlashAttributes().get("error"));

    when(accountService.withdraw(account, amount)).thenReturn(null);
    RedirectAttributesModelMap succeeded = new RedirectAttributesModelMap();
    assertEquals("redirect:/dashboard", controller.withdraw(account, amount, succeeded));
    assertTrue(succeeded.getFlashAttributes().isEmpty());
  }

  @Test
  void transferAddsFlashErrorOnlyWhenServiceFails() {
    BigDecimal amount = new BigDecimal("10.00");
    when(accountService.transferAmount(account, "bob", amount)).thenReturn("Recipient not found.");
    RedirectAttributesModelMap failed = new RedirectAttributesModelMap();

    assertEquals("redirect:/dashboard", controller.transfer(account, "bob", amount, failed));
    assertEquals("Recipient not found.", failed.getFlashAttributes().get("error"));

    when(accountService.transferAmount(account, "bob", amount)).thenReturn(null);
    RedirectAttributesModelMap succeeded = new RedirectAttributesModelMap();
    assertEquals("redirect:/dashboard", controller.transfer(account, "bob", amount, succeeded));
    assertTrue(succeeded.getFlashAttributes().isEmpty());
  }

  @Test
  void transactionsAddsPagedHistoryAndMetadata() {
    Page<Transaction> page = Page.empty();
    when(accountService.getFreshAccount(account)).thenReturn(account);
    when(accountService.getTransactionPage(account, 0)).thenReturn(page);
    Model model = new ExtendedModelMap();

    String view = controller.transactions(account, 0, model);

    assertEquals("transactions", view);
    assertSame(account, model.getAttribute("account"));
    assertEquals(page.getContent(), model.getAttribute("transactions"));
    assertEquals(0, model.getAttribute("currentPage"));
    assertEquals(page.getTotalPages(), model.getAttribute("totalPages"));
    assertEquals(page.getTotalElements(), model.getAttribute("totalElements"));
  }
}
