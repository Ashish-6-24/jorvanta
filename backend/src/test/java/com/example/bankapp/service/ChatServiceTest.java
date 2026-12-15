package com.example.bankapp.service;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.content;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.method;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

import com.example.bankapp.model.Account;
import com.example.bankapp.model.Transaction;
import com.example.bankapp.repository.AccountRepository;
import com.example.bankapp.repository.TransactionRepository;
import java.math.BigDecimal;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestTemplate;

@ExtendWith(MockitoExtension.class)
class ChatServiceTest {

  @Mock private AccountRepository accountRepository;
  @Mock private TransactionRepository transactionRepository;
  @Mock private PasswordEncoder passwordEncoder;

  private RestTemplate restTemplate;
  private MockRestServiceServer mockServer;
  private ChatService service;

  @BeforeEach
  void setUp() {
    AccountService accountService =
        new AccountService(accountRepository, transactionRepository, passwordEncoder);
    restTemplate = new RestTemplate();
    mockServer = MockRestServiceServer.bindTo(restTemplate).build();
    service = new ChatService(accountService, restTemplate);
    ReflectionTestUtils.setField(service, "ollamaUrl", "http://ollama:11434");
    ReflectionTestUtils.setField(service, "model", "tinyllama");
  }

  @Test
  void rejectsBlankMessageWithoutCallingOllama() {
    Account account = new Account("ashish12", "encoded");
    assertEquals("Please enter a message.", service.chat(account, "   "));
    mockServer.verify();
  }

  @Test
  void sendsProseContextAndFewShotExamplesAndReturnsTrimmedReply() {
    Account account = new Account("ashish12", "encoded");
    account.setId(1L);
    account.setBalance(new BigDecimal("6000.00"));
    Transaction tx =
        new Transaction(
            new BigDecimal("6000.00"), "Deposit", LocalDateTime.of(2026, 12, 14, 12, 0), account);
    when(accountRepository.findById(1L)).thenReturn(Optional.of(account));
    when(transactionRepository.findTop5ByAccountIdOrderByTimestampDescIdDesc(1L))
        .thenReturn(List.of(tx));

    mockServer
        .expect(requestTo("http://ollama:11434/api/chat"))
        .andExpect(method(HttpMethod.POST))
        .andExpect(content().string(containsString("current balance is $6000.00")))
        .andExpect(content().string(not(containsString("- Current balance:"))))
        .andExpect(content().string(containsString("Hi alice! Your current balance is $125.50.")))
        .andRespond(
            withSuccess(
                "{\"message\":{\"content\":\"  Hi ashish12! Your current balance is $6000.00. \"}}",
                MediaType.APPLICATION_JSON));

    String reply = service.chat(account, "what is my balance?");
    assertEquals("Hi ashish12! Your current balance is $6000.00.", reply);
    mockServer.verify();
  }

  @Test
  void returnsFriendlyMessageWhenOllamaIsUnreachable() {
    Account account = new Account("ashish12", "encoded");
    account.setId(1L);
    when(accountRepository.findById(1L)).thenReturn(Optional.of(account));
    when(transactionRepository.findTop5ByAccountIdOrderByTimestampDescIdDesc(1L))
        .thenReturn(List.of());

    mockServer
        .expect(requestTo("http://ollama:11434/api/chat"))
        .andRespond(
            request -> {
              throw new ResourceAccessException("Connection refused");
            });

    String reply = service.chat(account, "hello");
    assertTrue(reply.contains("AI assistant is unavailable"));
    mockServer.verify();
  }
}
