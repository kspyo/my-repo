package com.dohwa.hello;

import org.apache.ibatis.annotations.Mapper;

@Mapper
public interface HelloMapper {
    String selectMessage();
}
