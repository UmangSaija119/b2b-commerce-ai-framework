Id rid = [SELECT Id FROM UserRole WHERE Name = 'Astound Executive' LIMIT 1].Id;
User me = [SELECT Id, UserRoleId FROM User WHERE Id = :UserInfo.getUserId() LIMIT 1];
me.UserRoleId = rid;
update me;
System.debug('Assigned role Astound Executive to ' + me.Id);
