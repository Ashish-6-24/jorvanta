package com.example.bankapp;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/** Entrypoint for the JORVANTA Spring Boot banking application. */
@SpringBootApplication
public class BankappApplication {

  /** Starts the embedded web server and Spring application context. */
  public static void main(String[] args) {
    SpringApplication.run(BankappApplication.class, args);
  }
}
