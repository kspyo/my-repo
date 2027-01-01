package com.dohwa.hello;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class HelloController {

    public record HelloResponse(String message, String version) {
    }

    private final HelloService helloService;
    private final String version;

    public HelloController(HelloService helloService, @Value("${app.version}") String version) {
        this.helloService = helloService;
        this.version = version;
    }

    @GetMapping("/api/hello")
    public HelloResponse hello() {
        return new HelloResponse(helloService.getMessage(), version);
    }
}
