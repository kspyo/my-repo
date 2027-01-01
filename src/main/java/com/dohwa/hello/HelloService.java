package com.dohwa.hello;

import org.springframework.stereotype.Service;

@Service
public class HelloService {

    private final HelloMapper helloMapper;

    public HelloService(HelloMapper helloMapper) {
        this.helloMapper = helloMapper;
    }

    public String getMessage() {
        return helloMapper.selectMessage();
    }
}
