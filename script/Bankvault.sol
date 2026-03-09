// SPDX-License-Identifier: SEE LICENSE IN LICENSE
pragma solidity ^0.8.18;

/**
 * @title Vault
 * @author Omeenee
 * @notice This contract will accept stablecoins for salary payment processes
 */
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {Ownable } from "@openzeppelin/contracts/access/Ownable.sol";
contract Vault is  ReentrancyGuard , Ownable {
   
   ///// STORAGE VARIABLES ///////
    address private token_address;
    bool private isFrozen;
    // address private hr; 
    // address private accountant; 
    struct Employee {
        uint salary_per_month; 
        uint last_claim_time;
        uint balance; 
        bool active;
    }
    mapping (address => Employee) private s_employees;

   ///// ERROR DECLARATIONS ///////

    error Vault__NotAnEmployee();
    error Vault__ContractFrozen();
    error Vault__AmountCantBeZero();
    error Vault__TransferFailed();
    error Vault__InvalidAddress();
    error Vault__SalaryCantBeZero();
    error Vault__EmployeeExists();
    error  Vault__AddressCantBeAddressZero();
    error Vault__SalaryTooHigh();
    error Vault__EmployeeDeactivated();
    error Vault__InsufficientBalance(uint256);
    error Vault__InsufficientContractBalance(uint256);



    ///// EVENT DECLARATION ///////

    event Deposit(address , address , uint256);
    event EmployeeAdded(address , uint256);
    event SalaryUpdated(address , uint256);
    event EmployeeDeleted(address , uint256);
    event SalaryClaimed(address , uint256);
    
    // if we consider multiple token support in the future , we can use this list to keep track of supported tokens and their addresses. This would be useful for functions like mergeTokens where we need to loop through all supported tokens. For now, since we are only supporting one token, we can just use the mapping to check if a token is supported or not.
    // address[] private s_supportedTokensAddressList; 
    // mapping(address token => bool) private s_supportedTokens;

   ///// MODIFIER DECLARATION ///////
       modifier m_isFrozen {
    if ( isFrozen){
        revert Vault__ContractFrozen();
    }
    _;
   }
   modifier m_cantBeZero(uint256 amount){
    if (amount <= 0) {
        revert Vault__AmountCantBeZero();
    }
    _;
   }

   modifier onlyEmployee(){
        if(!s_employees[_msgSender()].active){
            revert Vault__NotAnEmployee();
        }
        _;
    }
    

   ///// FUNCTION DECLARATION ///////

constructor(address _token_address) Ownable (msg.sender){
    token_address = _token_address;
  
}
  //Just in case we opt for multiple token support in the future , we can use this modifier to check if the token is supported or not. For now , since we are only supporting one token , we can just check if the token address is equal to the token address we are supporting.
//   modifier m_isAllowedToken(address token) {
//     if (!s_supportedTokens[token]){
//         revert Vault__NotApprovedCoin();
//     }
//     _;
//    }


     function claimSalary(uint _amount) external onlyEmployee m_cantBeZero(_amount) m_isFrozen nonReentrant{
        Employee storage emp = s_employees[_msgSender()];
        _accrued_balance(_msgSender());
        IERC20 token = IERC20(token_address);
        uint256 contractBalance = token.balanceOf(address(this));
        if( emp.balance < _amount ){
            revert Vault__InsufficientBalance(emp.balance);
        }
        if( contractBalance < _amount){
            revert Vault__InsufficientContractBalance(contractBalance);
        }
        emp.balance -= _amount;
        (bool success ) = token.transfer(_msgSender() , _amount);
        if(!success){
            revert Vault__TransferFailed();
        }
        emit SalaryClaimed(_msgSender() , _amount);
        
    }

    /**
     * 
     * @param _amount THE AMOUNT OF TOKEN TO FUND THE CONTRACT WITH
     * @notice This function is responsible for funding the contract. The owner sends ERC20 token into the contract.
     */
    function deposit(
        // address token_address , 
        uint256 _amount) public
    //  m_isAllowedToken(token_address) 
     m_cantBeZero(_amount) nonReentrant onlyOwner m_isFrozen{
        IERC20 token = IERC20(token_address);
        // SENDS TOKEN FROM OWNER'S WALLET TO THE CONTRACT
        (bool success ) = token.transferFrom(_msgSender(), address(this) , _amount);
        if (!success){
            revert Vault__TransferFailed();
        }

        emit Deposit(msg.sender , address(token) , _amount);

    }
    /////////////////////
    /////Public View functions//////
    /////////////////////
   function getEmployee(address employee ) public view returns (Employee memory ){
    return s_employees [employee];
   }

    // function addSupportedTokens(address token) public onlyOwner{
    //     s_supportedTokens[token] = true;
    // }

    function freezeContract() public onlyOwner {
        _freeze();
    }

/**
 * 
 * @param _wallet_address the wallet address of the new employee
 * @param _salary the salary of the new employee
 * @notice this function is what helps to add new employee to the contract. 
 */
    function addEmployee (address _wallet_address , uint256 _salary) public onlyOwner m_cantBeZero(_salary) m_isFrozen {
        if(_wallet_address == address(0)){
            revert Vault__InvalidAddress();
        }
        
        if(s_employees[_wallet_address].active){
            revert Vault__EmployeeExists();
        }
        s_employees[_wallet_address] = Employee({
            salary_per_month : _salary, 
            last_claim_time : block.timestamp,
            balance : 0,
            active : true
        });
        emit EmployeeAdded(_wallet_address , _salary);
    }


    function removeEmployee(address employee
    //  , address _token
     ) public 
    // m_isAllowedToken(_token) 
    onlyOwner m_isFrozen {

       if(employee == address(0)){
            revert Vault__InvalidAddress();
        }
        Employee storage emp = s_employees[employee];
        _accrued_balance(employee);
        uint balance = emp.balance;
        emp.active = false; 
        emp.balance = 0 ; 
        emp.salary_per_month = 0 ; 
        emp.last_claim_time = 0 ; 

        if (balance > 0 ){
            IERC20 token = IERC20(token_address);
            (bool success) = token.transfer(employee , balance);
            if(!success){
                revert Vault__TransferFailed();
            }
        }        
        emit EmployeeDeleted(employee , balance);
    }

    // /**
    //  * @notice In situations where a single coin balance cant payout employee request , the owner can merge tokens into one single token to payout employee request.
    //  * - eg. we have usdt , usdc , dai. Each has a balance. We could merge usdc and dai into usdt .
    //  * Might seem inefficient at the moment but it is a solution to the problem of insufficient balance for a single token. We can optimize this function in the future by adding a swap function to swap tokens instead of merging them.
    //  * @param to where we'd send the tokens to . After all the merge , some other entity would be responsible for sending to the contract the required token to payout employee request. This is because the merge function would be called when we have insufficient balance for a single token to payout employee request. So after the merge , the owner would have to send the required token to the contract to payout employee request.
    //  * @param tokenWanted the token we want to merge into . This is the token we want to merge all other tokens into . After the merge , we would have a single token 
    //  * The swap will be implemented at a later time
    //  */
    // function mergeTokens(address to , address tokenWanted) public onlyOwner m_isFrozen m_isAllowedToken(tokenWanted){
    //     for (uint256 i = 0 ; i <  s_supportedTokensAddressList.length ; i++){
    //         address tokenAddress = s_supportedTokensAddressList[i];
            
    //         if ( tokenAddress != to && tokenAddress != tokenWanted){
    //             // GET THE ACTUAL TOKEN 
    //             IERC20 token = IERC20(tokenAddress);
    //             // get balance of this contract for this token
    //             (bool success ) = token.transfer(to , token.balanceOf(address(this)) );
    //             if (!success) {
    //                 revert Vault__TransferFailed();
    //             }
    //         }
    //     }
    // }


    /////   INTERNAL FUNCTIONS    ////////

    
    function _accrued_balance(address _wallet_address) internal {
        Employee storage emp = s_employees[_wallet_address];
        if(!emp.active)return;

        uint time_elapsed = block.timestamp - emp.last_claim_time;
        if(time_elapsed == 0) return;
        uint earned = (emp.salary_per_month * time_elapsed ) / 30 days;
        emp.balance += earned;
        emp.last_claim_time = block.timestamp;
    }
    function updateEmployee(address employee , uint256 _new_salary) public onlyOwner m_cantBeZero(_new_salary) {
         if(employee == address(0)){
            revert Vault__InvalidAddress();
        }
        
        if(_new_salary >= type(uint128).max){
            revert Vault__SalaryTooHigh();
        }
        Employee storage emp = s_employees[employee];
        if(!emp.active){
            revert Vault__EmployeeDeactivated();
        }
        if(emp.salary_per_month == _new_salary){
            return;
        }
        _accrued_balance(employee);
        emp.salary_per_month = _new_salary;

        emit SalaryUpdated(employee , _new_salary);
    }
    function _freeze() internal  {
        
        isFrozen = true ; 
    }


    function getContractBalance() public view returns(uint256){
        IERC20 token = IERC20(token_address);
        return token.balanceOf(address(this));
    }
 
}