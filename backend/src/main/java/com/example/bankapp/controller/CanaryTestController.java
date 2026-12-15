package com.example.bankapp.controller;

import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Lightweight probe endpoint for automated canary verification and error simulation. */
@RestController
@RequestMapping("/api")
public class CanaryTestController {

  private final boolean simulateCanaryError;

  /** Constructs the probe controller with optional canary failure simulation. */
  public CanaryTestController(
      @Value("${SIMULATE_CANARY_ERROR:${app.simulate-canary-error:false}}")
          boolean simulateCanaryError) {
    this.simulateCanaryError = simulateCanaryError;
  }

  /** Returns HTTP 200 OK by default or HTTP 500 when error simulation is enabled. */
  @GetMapping("/test")
  public ResponseEntity<Map<String, String>> test() {
    if (simulateCanaryError) {
      return ResponseEntity.status(HttpStatus.INTERNAL_SERVER_ERROR)
          .body(Map.of("status", "error", "reason", "simulated canary failure"));
    }
    return ResponseEntity.ok(Map.of("status", "ok"));
  }
}
