package com.example.bankapp;

import com.example.bankapp.model.Account;
import com.example.bankapp.service.AccountService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockHttpSession;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

import java.math.BigDecimal;
import java.util.UUID;

import static org.hamcrest.Matchers.containsString;
import static org.springframework.security.test.web.servlet.request.SecurityMockMvcRequestPostProcessors.csrf;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.redirectedUrl;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
class BankappApplicationTests {

	@Autowired
	private MockMvc mockMvc;

	@Autowired
	private AccountService accountService;

	@Test
	void contextLoads() {
	}

	@Test
	void authenticatedRootRedirectsToDashboard() throws Exception {
		String username = "root_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
		accountService.registerAccount(username, "Smoke-Password-987");
		MockHttpSession session = login(username);

		mockMvc.perform(get("/").session(session))
				.andExpect(status().is3xxRedirection())
				.andExpect(redirectedUrl("/dashboard"));
	}

	@Test
	void dashboardDisplaysAllAdditionalSectionsAsPreviews() throws Exception {
		String username = "preview_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
		accountService.registerAccount(username, "Smoke-Password-987");
		MockHttpSession session = login(username);

		mockMvc.perform(get("/dashboard").session(session))
				.andExpect(status().isOk())
				.andExpect(content().string(containsString("UI preview")))
				.andExpect(content().string(containsString("Cards")))
				.andExpect(content().string(containsString("Payments / bills")))
				.andExpect(content().string(containsString("Savings goals")))
				.andExpect(content().string(containsString("Spending analytics")))
				.andExpect(content().string(containsString("Profile / settings")))
				.andExpect(content().string(containsString("Loans")))
				.andExpect(content().string(containsString("href=\"/dashboard#cards\"")))
				.andExpect(content().string(containsString("href=\"/dashboard#bill-payments\"")))
				.andExpect(content().string(containsString("href=\"/dashboard#savings-goals\"")))
				.andExpect(content().string(containsString("href=\"/dashboard#spending-analytics\"")))
				.andExpect(content().string(containsString("href=\"/dashboard#profile-settings\"")))
				.andExpect(content().string(containsString("href=\"/dashboard#loans\"")));
	}

	@Test
	void dashboardShowsFreshBalanceAfterAnotherAccountTransfersFunds() throws Exception {
		String suffix = UUID.randomUUID().toString().replace("-", "").substring(0, 12);
		String senderUsername = "sender_" + suffix;
		String recipientUsername = "recipient_" + suffix;
		accountService.registerAccount(senderUsername, "Smoke-Password-987");
		accountService.registerAccount(recipientUsername, "Smoke-Password-987");
		Account sender = accountService.loadUserByUsername(senderUsername);
		accountService.deposit(sender, new BigDecimal("25.00"));

		MockHttpSession recipientSession = login(recipientUsername);
		MockHttpSession senderSession = login(senderUsername);

		mockMvc.perform(post("/transfer")
						.session(senderSession)
						.with(csrf())
						.param("toUsername", recipientUsername)
						.param("amount", "10.00"))
				.andExpect(status().is3xxRedirection())
				.andExpect(redirectedUrl("/dashboard"));

		mockMvc.perform(get("/dashboard").session(recipientSession))
				.andExpect(status().isOk())
				.andExpect(content().string(containsString("10.00")));
	}

	@Test
	void rejectsNegativeDepositWithoutChangingBalance() throws Exception {
		String suffix = UUID.randomUUID().toString().replace("-", "").substring(0, 12);
		String username = "negative_" + suffix;
		accountService.registerAccount(username, "Smoke-Password-987");
		MockHttpSession session = login(username);

		mockMvc.perform(post("/deposit")
						.session(session)
						.with(csrf())
						.param("amount", "-5.00"))
				.andExpect(status().is3xxRedirection())
				.andExpect(redirectedUrl("/dashboard"));

		mockMvc.perform(get("/dashboard").session(session))
				.andExpect(status().isOk())
				.andExpect(content().string(containsString("0.00")));
	}

	private MockHttpSession login(String username) throws Exception {
		MvcResult result = mockMvc.perform(post("/login")
						.with(csrf())
						.param("username", username)
						.param("password", "Smoke-Password-987"))
				.andExpect(status().is3xxRedirection())
				.andExpect(redirectedUrl("/dashboard"))
				.andReturn();
		return (MockHttpSession) result.getRequest().getSession(false);
	}
}
