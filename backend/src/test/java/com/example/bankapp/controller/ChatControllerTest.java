package com.example.bankapp.controller;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.example.bankapp.model.Account;
import com.example.bankapp.service.ChatRateLimiter;
import com.example.bankapp.service.ChatService;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;

class ChatControllerTest {

  private ChatService chatService;
  private ChatRateLimiter rateLimiter;
  private ChatController controller;
  private Account account;

  @BeforeEach
  void setUp() {
    chatService = mock(ChatService.class);
    rateLimiter = new ChatRateLimiter();
    controller = new ChatController(chatService, rateLimiter);
    account = new Account("alice", "encoded");
  }

  @Test
  void returnsReplyAndReleasesPermitOnSuccess() {
    when(chatService.chat(account, "hello")).thenReturn("Hi alice");

    ResponseEntity<Map<String, String>> response =
        controller.chat(account, Map.of("message", "hello"));

    assertEquals(HttpStatus.OK, response.getStatusCode());
    assertEquals("Hi alice", response.getBody().get("reply"));
    assertEquals(ChatRateLimiter.Result.OK, rateLimiter.tryAcquire("alice"));
  }

  @Test
  void truncatesMessagesLongerThanMaxLength() {
    String longMessage = "x".repeat(1005);
    when(chatService.chat(account, "x".repeat(1000))).thenReturn("trimmed");

    ResponseEntity<Map<String, String>> response =
        controller.chat(account, Map.of("message", longMessage));

    assertEquals(HttpStatus.OK, response.getStatusCode());
    verify(chatService).chat(account, "x".repeat(1000));
  }

  @Test
  void defaultsMissingMessageToEmptyString() {
    when(chatService.chat(account, "")).thenReturn("Please enter a message.");

    ResponseEntity<Map<String, String>> response = controller.chat(account, Map.of());

    assertEquals("Please enter a message.", response.getBody().get("reply"));
    verify(chatService).chat(account, "");
  }

  @Test
  void returnsBusyWhenUserAlreadyHasInFlightRequest() {
    assertEquals(ChatRateLimiter.Result.OK, rateLimiter.tryAcquire("alice"));

    ResponseEntity<Map<String, String>> response =
        controller.chat(account, Map.of("message", "hello"));

    assertEquals(HttpStatus.TOO_MANY_REQUESTS, response.getStatusCode());
    assertTrue(response.getBody().get("reply").contains("still working"));
    verifyNoInteractions(chatService);
    rateLimiter.release("alice");
  }

  @Test
  void returnsTooManyWhenMinuteQuotaExhausted() {
    for (int i = 0; i < 10; i++) {
      assertEquals(ChatRateLimiter.Result.OK, rateLimiter.tryAcquire("alice"));
      rateLimiter.release("alice");
    }

    ResponseEntity<Map<String, String>> response =
        controller.chat(account, Map.of("message", "hello"));

    assertEquals(HttpStatus.TOO_MANY_REQUESTS, response.getStatusCode());
    assertTrue(response.getBody().get("reply").contains("too quickly"));
    verifyNoInteractions(chatService);
  }
}
